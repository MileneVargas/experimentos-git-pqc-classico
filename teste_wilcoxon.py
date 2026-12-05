#!/usr/bin/env python3

#Teste de Postos Sinalizados de Wilcoxon entre os cenarios classico e pos-quantico.

#Uso: python3 teste_wilcoxon.py arquivo.csv [--alfa 0.05]

import argparse
import sys
from pathlib import Path

import pandas as pd
from scipy.stats import wilcoxon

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
    if pd.isna(p):
        return "n/a"
    return "< 0,001" if p < 0.001 else f"{p:.3f}".replace(".", ",")


def parear(dados: pd.DataFrame, coluna: str) -> pd.DataFrame:
    """Monta uma tabela com uma linha por repeticao: colunas classico e pqc."""
    tab = dados.pivot_table(index="repeticao", columns="cenario",
                            values=coluna, aggfunc="first")
    for c in ("classico", "pqc"):
        if c not in tab.columns:
            sys.exit(f"ERRO: faltam dados do cenario {c} para {coluna}")
    sem_par = tab[tab[["classico", "pqc"]].isna().any(axis=1)]
    if not sem_par.empty:
        print(f"AVISO: {len(sem_par)} repeticao(oes) sem par em {coluna} foram ignoradas.")
    return tab.dropna(subset=["classico", "pqc"])


def testar(tab: pd.DataFrame, alfa: float) -> dict:
    c, p_ = tab["classico"], tab["pqc"]
    dif = p_ - c
    if (dif == 0).all():
        stat, p = float("nan"), 1.0
    else:
        stat, p = wilcoxon(p_, c, alternative="two-sided")
    med_c, med_p = c.median(), p_.median()
    return {
        "n_pares": len(tab),
        "mediana_classico": med_c,
        "mediana_pqc": med_p,
        "media_classico": c.mean(),
        "media_pqc": p_.mean(),
        "mediana_diferencas": dif.median(),
        "pares_pqc_maior": int((dif > 0).sum()),
        "pares_pqc_menor": int((dif < 0).sum()),
        "pares_empate": int((dif == 0).sum()),
        "dif_mediana_pct": (med_p - med_c) / med_c * 100 if med_c else float("nan"),
        "W": stat,
        "p_valor": p,
        "significativo": "sim" if p < alfa else "nao",
    }


def preparar(dados: pd.DataFrame, obrigatorias: list) -> pd.DataFrame:
    faltando = [c for c in obrigatorias if c not in dados.columns]
    if faltando:
        sys.exit(f"ERRO: colunas ausentes no CSV: {faltando}")
    falhas = dados[dados["status"] != "sucesso"]
    if not falhas.empty:
        print(f"AVISO: {len(falhas)} linha(s) sem status 'sucesso' foram ignoradas.")
    return dados[dados["status"] == "sucesso"]


def main() -> None:
    parser = argparse.ArgumentParser(description="Teste de Wilcoxon pareado por metrica")
    parser.add_argument("csv", help="CSV gerado pelos scripts do experimento")
    parser.add_argument("--alfa", type=float, default=0.05,
                        help="nivel de significancia (padrao 0.05 = 5%%)")
    args = parser.parse_args()

    dados = pd.read_csv(args.csv)
    saida = Path(args.csv).with_name(Path(args.csv).stem + "_wilcoxon.csv")

    # CSV de handshake (KEX ou sessao SSH): uma metrica, sem coluna operacao.
    for coluna, nome in HANDSHAKE.items():
        if "operacao" not in dados.columns and coluna in dados.columns:
            dados = preparar(dados, ["cenario", "status", "repeticao", coluna])
            r = {"metrica": nome, **testar(parear(dados, coluna), args.alfa)}
            print(f"\nTeste de Postos Sinalizados de Wilcoxon (bilateral, pareado), alfa = {args.alfa}")
            print(f"Arquivo: {args.csv}\n")
            print(f"Metrica: {nome}")
            print(f"  Pares (repeticoes):  {r['n_pares']}")
            print(f"  Mediana classico:    {r['mediana_classico']:.3f}")
            print(f"  Mediana PQC:         {r['mediana_pqc']:.3f}")
            print(f"  Mediana das difs.:   {r['mediana_diferencas']:+.3f}  (PQC - classico)")
            print(f"  PQC maior/menor/empate: {r['pares_pqc_maior']}/{r['pares_pqc_menor']}/{r['pares_empate']}")
            print(f"  W = {r['W']:.1f} | p-valor = {p_tcc(r['p_valor'])} | significativo: {r['significativo']}")
            res = pd.DataFrame([r])
            res["p_valor_tcc"] = res["p_valor"].apply(p_tcc)
            res.to_csv(saida, index=False, float_format="%.6g")
            print(f"Resultados salvos em: {saida}")
            return

    dados = preparar(dados, ["operacao", "cenario", "status", "repeticao", *METRICAS])
    linhas = []
    for op in OPERACOES:
        sub = dados[dados["operacao"] == op]
        for coluna, nome in METRICAS.items():
            linhas.append({"operacao": op, "metrica": nome,
                           **testar(parear(sub, coluna), args.alfa)})
    res = pd.DataFrame(linhas)
    res["p_valor_tcc"] = res["p_valor"].apply(p_tcc)

    print(f"\nTeste de Postos Sinalizados de Wilcoxon (bilateral, pareado), alfa = {args.alfa}")
    print(f"Arquivo: {args.csv}\n")
    print(f"{'Operacao':<8} {'Metrica':<17} {'Pares':>5} {'Med. classico':>14} {'Med. PQC':>12} "
          f"{'Dif. %':>7} {'W':>8} {'p-valor':>10}  Signif.")
    for _, r in res.iterrows():
        print(f"{r.operacao:<8} {r.metrica:<17} {r.n_pares:>5} {r.mediana_classico:>14.3f} "
              f"{r.mediana_pqc:>12.3f} {r.dif_mediana_pct:>+7.2f} {r.W:>8.1f} "
              f"{r.p_valor_tcc:>10}  {r.significativo}")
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
    print("\nVALOR DE P - WILCOXON (formato do TCC)")
    print(tabela.to_string())

    res.to_csv(saida, index=False, float_format="%.6g")
    print(f"Resultados salvos em: {saida}")


if __name__ == "__main__":
    main()
