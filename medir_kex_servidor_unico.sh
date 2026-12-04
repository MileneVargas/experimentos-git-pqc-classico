#!/usr/bin/env bash
# Medicao do intervalo KEX inicial observado pelo cliente OQS-OpenSSH
# 200 conexoes novas: 100 classico (curve25519-sha256), 100 PQC (mlkem768-sha256).
# Uso: bash medir_kex_servidor_unico.sh simular
#      bash medir_kex_servidor_unico.sh executar
set -Eeuo pipefail
export LC_ALL=C
umask 077

BASE="$HOME/experimentos-tcc"
SSH_BIN="/home/tcc/openssh-kex/ssh"
SSH_ORIGINAL="/home/tcc/oqs-openssh/bin/ssh"
SSH_KEY="/home/tcc/.ssh/id_ed25519_tcc"
SSH_PORT=2223
USUARIO=tcc
IP_SERVIDOR=192.168.50.40
KEX_CLASSICO=curve25519-sha256
KEX_PQC=mlkem768-sha256
INTERVALO_SEGUNDOS=2
TOTAL=200
POR_CENARIO=100

mapfile -t PLANO <<'PLANO_FIXO'
1 pqc 001
2 classico 001
3 pqc 002
4 classico 002
5 classico 003
6 pqc 003
7 classico 004
8 pqc 004
9 classico 005
10 pqc 005
11 pqc 006
12 classico 006
13 pqc 007
14 classico 007
15 classico 008
16 pqc 008
17 pqc 009
18 classico 009
19 pqc 010
20 classico 010
21 pqc 011
22 classico 011
23 pqc 012
24 classico 012
25 classico 013
26 pqc 013
27 classico 014
28 pqc 014
29 classico 015
30 pqc 015
31 pqc 016
32 classico 016
33 pqc 017
34 classico 017
35 pqc 018
36 classico 018
37 pqc 019
38 classico 019
39 classico 020
40 pqc 020
41 classico 021
42 pqc 021
43 pqc 022
44 classico 022
45 pqc 023
46 classico 023
47 pqc 024
48 classico 024
49 pqc 025
50 classico 025
51 pqc 026
52 classico 026
53 classico 027
54 pqc 027
55 pqc 028
56 classico 028
57 classico 029
58 pqc 029
59 classico 030
60 pqc 030
61 classico 031
62 pqc 031
63 pqc 032
64 classico 032
65 pqc 033
66 classico 033
67 classico 034
68 pqc 034
69 classico 035
70 pqc 035
71 classico 036
72 pqc 036
73 pqc 037
74 classico 037
75 classico 038
76 pqc 038
77 pqc 039
78 classico 039
79 classico 040
80 pqc 040
81 pqc 041
82 classico 041
83 classico 042
84 pqc 042
85 pqc 043
86 classico 043
87 classico 044
88 pqc 044
89 pqc 045
90 classico 045
91 pqc 046
92 classico 046
93 pqc 047
94 classico 047
95 classico 048
96 pqc 048
97 pqc 049
98 classico 049
99 pqc 050
100 classico 050
101 pqc 051
102 classico 051
103 pqc 052
104 classico 052
105 classico 053
106 pqc 053
107 classico 054
108 pqc 054
109 pqc 055
110 classico 055
111 classico 056
112 pqc 056
113 pqc 057
114 classico 057
115 classico 058
116 pqc 058
117 classico 059
118 pqc 059
119 pqc 060
120 classico 060
121 pqc 061
122 classico 061
123 classico 062
124 pqc 062
125 pqc 063
126 classico 063
127 pqc 064
128 classico 064
129 pqc 065
130 classico 065
131 pqc 066
132 classico 066
133 pqc 067
134 classico 067
135 classico 068
136 pqc 068
137 pqc 069
138 classico 069
139 classico 070
140 pqc 070
141 pqc 071
142 classico 071
143 classico 072
144 pqc 072
145 classico 073
146 pqc 073
147 pqc 074
148 classico 074
149 classico 075
150 pqc 075
151 pqc 076
152 classico 076
153 classico 077
154 pqc 077
155 classico 078
156 pqc 078
157 classico 079
158 pqc 079
159 classico 080
160 pqc 080
161 classico 081
162 pqc 081
163 classico 082
164 pqc 082
165 classico 083
166 pqc 083
167 classico 084
168 pqc 084
169 classico 085
170 pqc 085
171 pqc 086
172 classico 086
173 classico 087
174 pqc 087
175 classico 088
176 pqc 088
177 classico 089
178 pqc 089
179 classico 090
180 pqc 090
181 classico 091
182 pqc 091
183 classico 092
184 pqc 092
185 classico 093
186 pqc 093
187 pqc 094
188 classico 094
189 classico 095
190 pqc 095
191 classico 096
192 pqc 096
193 classico 097
194 pqc 097
195 classico 098
196 pqc 098
197 classico 099
198 pqc 099
199 pqc 100
200 classico 100
PLANO_FIXO

falha() { printf 'ERRO: %s\n' "$*" >&2; exit 1; }
modo="${1:-simular}"
[[ "$modo" == simular || "$modo" == executar ]] || falha "Use: $0 simular|executar"
[[ ${#PLANO[@]} -eq $TOTAL ]] || falha "Plano precisa ter $TOTAL entradas"
declare -A total=() repeticoes=()
idx=0
for item in "${PLANO[@]}"; do
    idx=$((idx + 1))
    read -r ordem cenario rep <<< "$item"
    [[ "$ordem" =~ ^[0-9]+$ && "$rep" =~ ^[0-9]{3}$ ]] || falha "Plano invalido: $item"
    (( 10#$ordem == idx )) || falha "Ordem fora de sequencia: $item"
    (( 10#$rep == (idx - 1) / 2 + 1 )) || falha "Repeticao fora do bloco: $item"
    [[ "$cenario" == classico || "$cenario" == pqc ]] || falha "Cenario invalido: $item"
    chave="$cenario/$rep"
    [[ -z "${repeticoes[$chave]:-}" ]] || falha "Repeticao duplicada: $chave"
    repeticoes[$chave]=1
    total[$cenario]=$(( ${total[$cenario]:-0} + 1 ))
done
[[ ${total[classico]:-0} -eq $POR_CENARIO && ${total[pqc]:-0} -eq $POR_CENARIO ]] || falha 'Contagem dos cenarios incorreta'

if [[ "$modo" == simular ]]; then
    echo 'Ordem | Cenario | Repeticao'
    for item in "${PLANO[@]}"; do
        read -r ordem cenario rep <<< "$item"
        printf '%5s | %-8s | %s\n' "$ordem" "$cenario" "$rep"
    done
    echo "Total: $TOTAL conexoes ($POR_CENARIO classico, $POR_CENARIO PQC) no servidor $IP_SERVIDOR. Nenhuma conexao SSH executada."
    exit 0
fi

[[ -x "$SSH_BIN" ]] || falha "SSH instrumentado nao encontrado: $SSH_BIN"
[[ -r "$SSH_KEY" ]] || falha "Chave nao encontrada: $SSH_KEY"
command -v flock >/dev/null || falha 'flock nao encontrado'
mkdir -p "$BASE/resultados"
exec 9>"$BASE/.medir_kex.lock"
flock -n 9 || falha 'Outra medicao de KEX em andamento'

INSTANTE="$(date -u +%Y%m%dT%H%M%SZ)"
PASTA="$BASE/resultados/kex_servidor_unico_${INSTANTE}_$$"
mkdir "$PASTA" || falha "Nao foi possivel criar $PASTA"
CSV="$PASTA/resultados.csv"
META="$PASTA/metadados.txt"
printf 'ordem,cenario,repeticao,kex_configurado,tempo_kex_ms,status,inicio_utc\n' > "$CSV"
{
    echo "tipo=KEX inicial observado pelo cliente instrumentado"
    echo "criterio=intervalo instrumentado entre KEXINIT e NEWKEYS; inclui comunicacao e processamento"
    echo "observacao=nao corresponde isoladamente ao calculo criptografico"
    echo "arquitetura=servidor_unico; KEX escolhido somente pelo cliente"
    echo "inicio_utc=$(date -u +%FT%TZ)"
    echo "host=$(hostname)"
    echo "ssh_instrumentado=$SSH_BIN"
    echo "ssh_original_preservado=$SSH_ORIGINAL"
    echo "ssh_versao=$($SSH_BIN -V 2>&1)"
    echo "script_sha256=$(sha256sum "$0" | cut -d' ' -f1)"
    echo "ssh_porta=$SSH_PORT"
    echo "ip_servidor=$IP_SERVIDOR"
    echo "kex_classico=$KEX_CLASSICO"
    echo "kex_pqc=$KEX_PQC"
    echo "intervalo_entre_conexoes_segundos=$INTERVALO_SEGUNDOS"
    echo "sequencia=100 blocos fixos de 2 conexoes, 1 de cada cenario por bloco"
} > "$META"

conectar() {
    "$SSH_BIN" -F /dev/null -p "$SSH_PORT" -i "$SSH_KEY" \
        -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=10 \
        -o StrictHostKeyChecking=yes -o ControlMaster=no -o ControlPath=none \
        -o ControlPersist=no -o "KexAlgorithms=$1" \
        "$USUARIO@$IP_SERVIDOR" true 2>&1
}

# Verificacao fora da coleta: uma conexao por cenario (nao entra no CSV).
for cenario in classico pqc; do
    if [[ "$cenario" == classico ]]; then KEX="$KEX_CLASSICO"; else KEX="$KEX_PQC"; fi
    echo "Verificando instrumentacao: $cenario ($KEX)..."
    saida=$(conectar "$KEX") || falha "SSH falhou na verificacao ($cenario): $saida"
    [[ "$saida" =~ TCC_KEX_INITIAL_MS=([0-9]+\.[0-9]{3}) ]] || falha "Marcador ausente na verificacao ($cenario): $saida"
    echo "  OK: ${BASH_REMATCH[1]} ms"
done

echo "Iniciando $TOTAL medicoes; resultados em: $CSV"
for item in "${PLANO[@]}"; do
    read -r ordem cenario rep <<< "$item"
    if [[ "$cenario" == classico ]]; then KEX="$KEX_CLASSICO"; else KEX="$KEX_PQC"; fi
    sleep "$INTERVALO_SEGUNDOS"
    inicio_utc="$(date -u +%Y-%m-%dT%H:%M:%S.%3NZ)"
    if ! saida=$(conectar "$KEX"); then
        printf '%s,%s,%s,%s,,falha,%s\n' "$ordem" "$cenario" "$rep" "$KEX" "$inicio_utc" >> "$CSV"
        falha "Conexao $ordem falhou: $saida. CSV parcial preservado: $CSV"
    fi
    # Exigir exatamente um marcador de KEX por conexao.
    marcador="$(printf '%s\n' "$saida" | grep -E '^TCC_KEX_INITIAL_MS=[0-9]+\.[0-9]{3}$' || true)"
    [[ "$(printf '%s\n' "$marcador" | grep -c '^TCC_KEX_INITIAL_MS=' || true)" -eq 1 ]] || falha "Marcador ausente ou duplicado na ordem $ordem: $saida"
    tempo="${marcador#TCC_KEX_INITIAL_MS=}"
    printf '%s,%s,%s,%s,%s,sucesso,%s\n' "$ordem" "$cenario" "$rep" "$KEX" "$tempo" "$inicio_utc" >> "$CSV"
    printf '[%03d/%d] %-8s rep %s | KEX %s ms\n' "$ordem" "$TOTAL" "$cenario" "$rep" "$tempo"
done
printf '\nCONCLUIDO: %d medicoes de KEX. CSV: %s\n' "$TOTAL" "$CSV"
