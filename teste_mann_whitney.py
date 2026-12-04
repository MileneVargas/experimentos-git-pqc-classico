#!/usr/bin/env python3
"""
Teste U de Mann-Whitney entre os cenários clássico e pós-quântico.

Uso: python3 teste_mann_whitney.py arquivo.csv

Funciona com os CSVs do experimento Git, da troca de chaves e da sessão SSH.
Requer pandas e scipy.
"""
import argparse
import sys
from pathlib import Path

import pandas as pd
from scipy.stats import mannwhitneyu

METRICAS = {
    "tempo_ms": "Tempo (ms)",
    "cpu_percentual": "CPU (%)",
    "memoria_max_kb": "Memoria max (KB)",
    "rx_bytes": "RX (bytes)",
    "tx_bytes": "TX (bytes)",
}
OPERACOES = ["clone", "pull", "push"]
HANDSHAKE = {
    "tempo_kex_ms": "Tempo do KEX (ms)",
    "tempo_sessao_ssh_ms": "Tempo da sessao SSH (ms)",
}


def p_tcc(p: float) -> str:
    return "< 0,001" if p < 0.001 else f"{p:.3f}".replace(".", ",")


def analisar_handshake(dados: pd.DataFrame, coluna: str, nome: str, alfa: float, arquivo: str) -> None:
    faltando = [c for c in ["cenario", "status", coluna] if c not in dados.columns]
    if faltando:
        sys.exit(f"ERRO: colunas ausentes no CSV: {faltando}")
    falhas = dados[dados["status"] != "sucesso"]
    if not falhas.empty:
        print(f"AVISO: {len(falhas)} linha(s) sem status 'sucesso' foram ignoradas.")
    dados = dados[dados["status"] == "sucesso"]
    classico = dados[dados["cenario"] == "classico"][coluna]
    pqc = dados[dados["cenario"] == "pqc"][coluna]
    if classico.empty or pqc.empty:
        sys.exit("ERRO: faltam dados de um dos cenarios")
    if len(classico) != len(pqc):
        print("AVISO: os grupos nao tem o mesmo numero de medicoes; confira o CSV.")

    u, p = mannwhitneyu(classico, pqc, alternative="two-sided")
    med_c, med_p = classico.median(), pqc.median()
    res = pd.DataFrame([{
        "metrica": nome,
        "n_classico": len(classico),
        "n_pqc": len(pqc),
        "mediana_classico": med_c,
        "mediana_pqc": med_p,
        "media_classico": classico.mean(),
        "media_pqc": pqc.mean(),
        "desvio_classico": classico.std(),
        "desvio_pqc": pqc.std(),
        "dif_mediana_pct": (med_p - med_c) / med_c * 100,
        "U": u,
        "p_valor": p,
        "p_valor_tcc": p_tcc(p),
        "significativo": "sim" if p < alfa else "nao",
    }])

    r = res.iloc[0]
    print(f"\nTeste U de Mann-Whitney (bilateral), alfa = {alfa}")
    print(f"Arquivo: {arquivo}\n")
    print(f"Metrica: {nome}")
    print(f"  n (classico/PQC):   {r.n_classico}/{r.n_pqc}")
    print(f"  Mediana classico:   {r.mediana_classico:.3f}")
    print(f"  Mediana PQC:        {r.mediana_pqc:.3f}")
    print(f"  Media classico:     {r.media_classico:.3f} (desvio {r.desvio_classico:.3f})")
    print(f"  Media PQC:          {r.media_pqc:.3f} (desvio {r.desvio_pqc:.3f})")
    print(f"  Dif. % (mediana):   {r.dif_mediana_pct:+.2f}  (negativo = PQC menor)")
    print(f"  U = {r.U:.1f} | p-valor = {r.p_valor_tcc} | significativo: {r.significativo}")

    saida = Path(arquivo).with_name(Path(arquivo).stem + "_mann_whitney.csv")
    res.to_csv(saida, index=False, float_format="%.6g")
    print(f"Resultados salvos em: {saida}")


def main() -> None:
    parser = argparse.ArgumentParser(description="Teste U de Mann-Whitney por metrica")
    parser.add_argument("csv", help="CSV gerado pelo experimento_git.sh")
    parser.add_argument("--alfa", type=float, default=0.05,
                        help="nivel de significancia (padrao 0.05 = 5%%)")
    args = parser.parse_args()

    dados = pd.read_csv(args.csv)

    for coluna, nome in HANDSHAKE.items():
        if "operacao" not in dados.columns and coluna in dados.columns:
            analisar_handshake(dados, coluna, nome, args.alfa, args.csv)
            return

    faltando = [c for c in ["operacao", "cenario", "status", *METRICAS] if c not in dados.columns]
    if faltando:
        sys.exit(f"ERRO: colunas ausentes no CSV: {faltando}")
    falhas = dados[dados["status"] != "sucesso"]
    if not falhas.empty:
        print(f"AVISO: {len(falhas)} linha(s) sem status 'sucesso' foram ignoradas.")
    dados = dados[dados["status"] == "sucesso"]

    linhas = []
    for op in OPERACOES:
        for coluna, nome in METRICAS.items():
            classico = dados[(dados["operacao"] == op) & (dados["cenario"] == "classico")][coluna]
            pqc = dados[(dados["operacao"] == op) & (dados["cenario"] == "pqc")][coluna]
            if classico.empty or pqc.empty:
                sys.exit(f"ERRO: sem dados para {op}/{coluna}")

            u, p = mannwhitneyu(classico, pqc, alternative="two-sided")
            med_c, med_p = classico.median(), pqc.median()
            linhas.append({
                "operacao": op,
                "metrica": nome,
                "n_classico": len(classico),
                "n_pqc": len(pqc),
                "mediana_classico": med_c,
                "mediana_pqc": med_p,
                "media_classico": classico.mean(),
                "media_pqc": pqc.mean(),
                "dif_mediana_pct": (med_p - med_c) / med_c * 100 if med_c else float("nan"),
                "U": u,
                "p_valor": p,
                "significativo": "sim" if p < args.alfa else "nao",
            })

    res = pd.DataFrame(linhas)

    def p_tcc(p: float) -> str:
        return "< 0,001" if p < 0.001 else f"{p:.3f}".replace(".", ",")

    res["p_valor_tcc"] = res["p_valor"].apply(p_tcc)

    print(f"\nTeste U de Mann-Whitney (bilateral), alfa = {args.alfa}")
    print(f"Arquivo: {args.csv}\n")
    print(f"{'Operacao':<6} {'Metrica':<17} {'n':>7} {'Med. classico':>14} {'Med. PQC':>12} "
          f"{'Dif. %':>7} {'U':>8} {'p-valor':>10}  Signif.")
    for _, r in res.iterrows():
        n_txt = f"{r.n_classico}/{r.n_pqc}"
        print(f"{r.operacao:<6} {r.metrica:<17} {n_txt:>7} {r.mediana_classico:>14.3f} {r.mediana_pqc:>12.3f} "
              f"{r.dif_mediana_pct:>+7.2f} {r.U:>8.1f} {r.p_valor_tcc:>10}  {r.significativo}")
    if res["n_classico"].nunique() > 1 or res["n_pqc"].nunique() > 1 \
            or (res["n_classico"] != res["n_pqc"]).any():
        print("AVISO: os grupos nao tem o mesmo numero de medicoes; confira o CSV.")
    print("\nDif. % = (mediana PQC - mediana classico) / mediana classico. Negativo = PQC menor.")

    nomes_tcc = {
        "Tempo (ms)": "Tempo",
        "TX (bytes)": "Bytes enviados",
        "RX (bytes)": "Bytes recebidos",
        "CPU (%)": "CPU",
        "Memoria max (KB)": "Memória",
    }
    tabela = res.pivot(index="metrica", columns="operacao", values="p_valor_tcc")
    tabela = tabela.loc[list(nomes_tcc), ["push", "pull", "clone"]]
    tabela = tabela.rename(index=nomes_tcc, columns=str.capitalize)
    tabela.index.name = "Métrica"
    tabela.columns.name = None
    print("\nVALOR DE P (formato do TCC)")
    print(tabela.to_string())

    saida = Path(args.csv).with_name(Path(args.csv).stem + "_mann_whitney.csv")
    res.to_csv(saida, index=False, float_format="%.6g")
    print(f"Resultados salvos em: {saida}")


if __name__ == "__main__":
    main()