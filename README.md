# Experimentos Git sobre SSH com troca de chaves clássica e pós-quântica

Scripts e resultados do TCC de Milene Basso de Vargas (Ciência da Computação,
IFFar, 2026), que compara o desempenho das operações clone, pull e push do Git
via SSH com os algoritmos de troca de chaves Curve25519 (clássico) e
ML-KEM-768 (pós-quântico).

## Arquivos

- `preparar_servidor.sh`: configura o servidor
- `experimento_git.sh`: executa as operações Git
- `resultados_servidor_unico_rodada2.csv`: resultados das operações Git
- `medir_sessao_servidor_unico.sh`: mede o tempo da sessão SSH
- `resultados_sessao_servidor_unico.csv`: resultados da sessão SSH
- `preparar_ssh_kex.py` e `medir_kex_servidor_unico.sh`: medem o tempo da troca de chaves
- `resultados_kex_servidor_unico.csv`: resultados da troca de chaves
- `teste_wilcoxon.py`: faz a análise estatística (teste de postos com sinais de Wilcoxon, pareado por repetição)

## Uso

    bash preparar_servidor.sh instalar chave_do_cliente.pub   # no servidor
    bash experimento_git.sh preparar                          # no cliente
    bash experimento_git.sh executar
    bash medir_sessao_servidor_unico.sh executar
    bash medir_kex_servidor_unico.sh executar
    python3 teste_wilcoxon.py arquivo.csv
