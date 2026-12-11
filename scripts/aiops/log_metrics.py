#!/usr/bin/env python3
"""Lê o log JSON do proxy (stdin) e imprime: total erros_5xx pct_erro p95_ms.

Usado por scripts/auto-rollback.sh a cada janela de monitoramento.
Só biblioteca padrão (roda em qualquer EC2 com Python 3).
"""
import argparse
import json
import sys


def percentil(valores, p):
    if not valores:
        return 0.0
    ordenados = sorted(valores)
    k = max(0, min(len(ordenados) - 1, round(p / 100 * (len(ordenados) - 1))))
    return ordenados[k]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--color", help="filtra uma cor (blue/green)")
    args = ap.parse_args()

    total = erros = 0
    tempos = []
    for linha in sys.stdin:
        linha = linha.strip()
        if not linha.startswith("{"):
            continue  # ignora linhas de notice do nginx
        try:
            ev = json.loads(linha)
        except json.JSONDecodeError:
            continue
        if ev.get("uri") == "/proxy-health":
            continue
        if args.color and ev.get("color") != args.color:
            continue
        total += 1
        if int(ev.get("status", 0)) >= 500:
            erros += 1
        tempos.append(float(ev.get("rt", 0)) * 1000)

    pct = (erros / total * 100) if total else 0.0
    print(f"{total} {erros} {pct:.1f} {int(percentil(tempos, 95))}")


if __name__ == "__main__":
    main()
