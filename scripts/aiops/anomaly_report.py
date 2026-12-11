#!/usr/bin/env python3
"""AIOps simplificado para o Moodle (Aula 12).

Lê o log JSON do proxy blue/green (arquivo ou stdin), agrupa em janelas de tempo e
detecta anomalias comparando cada janela com a linha de base das janelas anteriores
(z-score), como o CloudWatch Anomaly Detection faz com bandas de desvio padrão.

Saída: relatório Markdown com a linha do tempo, as anomalias, a correlação com a cor
(blue/green) e a ação sugerida (casando sintomas com o runbook).
Com --bedrock, envia o resumo ao Amazon Bedrock (AWS CLI `bedrock-runtime converse`)
para uma análise de causa provável em linguagem natural.

Uso:
  docker compose -f deploy/blue-green/docker-compose.yml logs --no-log-prefix proxy \
    | python scripts/aiops/anomaly_report.py --janela 10 > relatorio.md
"""
import argparse
import json
import statistics
import subprocess
import sys
from collections import defaultdict
from datetime import datetime

Z_LIMITE = 3.0          # desvios-padrão acima da base = anomalia
MIN_BASE = 3            # janelas mínimas para formar a linha de base
ERRO_ABS_PCT = 5.0      # além do z-score, erro acima de 5% é sempre anomalia (SLO)


def ler_eventos(fluxo):
    for linha in fluxo:
        linha = linha.strip()
        if not linha.startswith("{"):
            continue
        try:
            ev = json.loads(linha)
        except json.JSONDecodeError:
            continue
        if ev.get("uri") == "/proxy-health":
            continue
        ev["_t"] = datetime.fromisoformat(ev["ts"])
        yield ev


def agrupar(eventos, janela_s):
    grupos = defaultdict(list)
    for ev in eventos:
        chave = int(ev["_t"].timestamp()) // janela_s * janela_s
        grupos[chave].append(ev)
    linhas = []
    for chave in sorted(grupos):
        evs = grupos[chave]
        tempos = sorted(float(e["rt"]) * 1000 for e in evs)
        erros = sum(1 for e in evs if int(e["status"]) >= 500)
        cores = defaultdict(lambda: [0, 0])
        for e in evs:
            cores[e["color"]][0] += 1
            cores[e["color"]][1] += int(e["status"]) >= 500
        linhas.append({
            "inicio": datetime.fromtimestamp(chave).strftime("%H:%M:%S"),
            "req": len(evs),
            "erro_pct": erros / len(evs) * 100,
            "p95": tempos[max(0, round(0.95 * (len(tempos) - 1)))],
            "cores": dict(cores),
        })
    return linhas


def detectar(linhas):
    for i, ln in enumerate(linhas):
        ln["anomalias"] = []
        base = [x for x in linhas[:i] if not x.get("anomalias")]
        if ln["erro_pct"] > ERRO_ABS_PCT:
            ln["anomalias"].append(f"erro {ln['erro_pct']:.0f}% > SLO {ERRO_ABS_PCT:.0f}%")
        if len(base) >= MIN_BASE:
            for met, nome in (("p95", "latência p95"), ("erro_pct", "taxa de erro")):
                serie = [x[met] for x in base]
                media = statistics.mean(serie)
                # piso do desvio: evita que variações minúsculas (11ms -> 31ms) virem
                # "anomalia" quando a linha de base é muito estável (desvio ~0)
                piso = 25.0 if met == "p95" else 1.0
                desvio = max(statistics.pstdev(serie), media * 0.25, piso)
                z = (ln[met] - media) / desvio
                if z > Z_LIMITE and not (met == "erro_pct" and ln["anomalias"]):
                    ln["anomalias"].append(f"{nome} z={z:.1f} (base {media:.0f})")
    return linhas


def diagnosticar(linhas):
    """Correlaciona anomalias com a cor e sugere ação (regras do runbook)."""
    anomalas = [ln for ln in linhas if ln["anomalias"]]
    if not anomalas:
        return "Nenhuma anomalia: comportamento dentro da linha de base.", "Nenhuma ação."
    erro_por_cor = defaultdict(lambda: [0, 0])
    for ln in anomalas:
        for cor, (req, err) in ln["cores"].items():
            erro_por_cor[cor][0] += req
            erro_por_cor[cor][1] += err
    culpada = max(erro_por_cor, key=lambda c: erro_por_cor[c][1] / max(erro_por_cor[c][0], 1))
    req, err = erro_por_cor[culpada]
    outras_ok = all(e == 0 for c, (r, e) in erro_por_cor.items() if c != culpada)
    if err and outras_ok:
        causa = (f"Os erros 5xx estão concentrados na cor **{culpada}** ({err}/{req} req nas "
                 f"janelas anômalas); a outra cor não apresenta erros. Indica falha na versão "
                 f"nova (container fora do ar/crash ou bug), não no banco compartilhado.")
        acao = "Executar `scripts/rollback.sh` (runbook R1: falha da versão nova)."
    elif err:
        causa = ("Erros em **todas** as cores ao mesmo tempo: o problema é comum aos dois "
                 "ambientes (PostgreSQL, moodledata ou o host).")
        acao = ("NÃO adianta trocar de cor. Seguir runbook R3: checar `pg_isready`, disco "
                "e memória do host; restaurar snapshot do RDS se houver corrupção.")
    else:
        causa = "Aumento de latência sem erros: degradação de desempenho (cache frio, CPU, I/O)."
        acao = "Runbook R2: verificar CPU/memória, purgar caches; rollback se p95 seguir alto."
    return causa, acao


def bedrock(resumo, modelo):
    prompt = ("Você é um engenheiro SRE. Analise as métricas de um Moodle com deploy "
              "blue/green e responda em português, em até 6 linhas: causa provável, "
              "impacto e ação recomendada.\n\n" + resumo)
    msgs = json.dumps([{"role": "user", "content": [{"text": prompt}]}])
    proc = subprocess.run(
        ["aws", "bedrock-runtime", "converse", "--model-id", modelo, "--messages", msgs,
         "--query", "output.message.content[0].text", "--output", "text"],
        capture_output=True, text=True, encoding="utf-8")
    if proc.returncode != 0:
        return f"(Bedrock indisponível: {proc.stderr.strip().splitlines()[-1] if proc.stderr else 'erro'})"
    return proc.stdout.strip()


def main():
    # Windows usa cp1252 no stdout por padrão; o relatório tem acentos e emoji
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    ap = argparse.ArgumentParser()
    ap.add_argument("arquivo", nargs="?", help="log JSON (padrão: stdin)")
    ap.add_argument("--janela", type=int, default=10, help="segundos por janela")
    ap.add_argument("--bedrock", action="store_true", help="pede análise ao Amazon Bedrock")
    ap.add_argument("--modelo", default="amazon.nova-lite-v1:0")
    args = ap.parse_args()

    fluxo = open(args.arquivo, encoding="utf-8") if args.arquivo else sys.stdin
    linhas = detectar(agrupar(ler_eventos(fluxo), args.janela))
    causa, acao = diagnosticar(linhas)

    out = ["# Relatório AIOps — Moodle blue/green", "",
           f"Janelas de {args.janela}s · linha de base por z-score (limite {Z_LIMITE}) · "
           f"SLO de erro {ERRO_ABS_PCT:.0f}%", "",
           "| Janela | Req | Erro 5xx | p95 (ms) | Cores (req/5xx) | Anomalia |",
           "|---|---:|---:|---:|---|---|"]
    for ln in linhas:
        cores = ", ".join(f"{c} {r}/{e}" for c, (r, e) in sorted(ln["cores"].items()))
        out.append(f"| {ln['inicio']} | {ln['req']} | {ln['erro_pct']:.0f}% | {ln['p95']:.0f} | "
                   f"{cores} | {'⚠️ ' + '; '.join(ln['anomalias']) if ln['anomalias'] else ''} |")
    out += ["", "## Diagnóstico (regras)", "", f"**Causa provável:** {causa}", "",
            f"**Ação sugerida:** {acao}"]
    if args.bedrock:
        resumo = "\n".join(out[4:])
        out += ["", f"## Análise do Amazon Bedrock ({args.modelo})", "", bedrock(resumo, args.modelo)]
    print("\n".join(out))


if __name__ == "__main__":
    main()
