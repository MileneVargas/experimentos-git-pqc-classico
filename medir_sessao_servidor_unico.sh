#!/usr/bin/env bash
# Etabelecimento de sessao SSH (SEM operacoes Git).
# 200 conexoes independentes: 100 classico, 100 PQC.
# Modos: simular | executar
set -Eeuo pipefail
export LC_ALL=C
umask 077

BASE="$HOME/experimentos-tcc"
SSH_BIN="/home/tcc/oqs-openssh/bin/ssh"
SSH_KEY="/home/tcc/.ssh/id_ed25519_tcc"
PORTA=2223
USUARIO=tcc
IP_SERVIDOR=192.168.50.40
KEX_CLASSICO=curve25519-sha256
KEX_PQC=mlkem768-sha256
INTERVALO_SEGUNDOS=2
TOTAL=200
POR_CENARIO=100

mapfile -t PLANO <<'ORDEM_FIXA'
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
15 pqc 008
16 classico 008
17 classico 009
18 pqc 009
19 classico 010
20 pqc 010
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
33 classico 017
34 pqc 017
35 pqc 018
36 classico 018
37 classico 019
38 pqc 019
39 pqc 020
40 classico 020
41 pqc 021
42 classico 021
43 classico 022
44 pqc 022
45 classico 023
46 pqc 023
47 classico 024
48 pqc 024
49 pqc 025
50 classico 025
51 pqc 026
52 classico 026
53 pqc 027
54 classico 027
55 classico 028
56 pqc 028
57 pqc 029
58 classico 029
59 classico 030
60 pqc 030
61 pqc 031
62 classico 031
63 classico 032
64 pqc 032
65 classico 033
66 pqc 033
67 pqc 034
68 classico 034
69 classico 035
70 pqc 035
71 classico 036
72 pqc 036
73 classico 037
74 pqc 037
75 pqc 038
76 classico 038
77 pqc 039
78 classico 039
79 classico 040
80 pqc 040
81 classico 041
82 pqc 041
83 pqc 042
84 classico 042
85 pqc 043
86 classico 043
87 classico 044
88 pqc 044
89 pqc 045
90 classico 045
91 pqc 046
92 classico 046
93 classico 047
94 pqc 047
95 pqc 048
96 classico 048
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
107 pqc 054
108 classico 054
109 pqc 055
110 classico 055
111 pqc 056
112 classico 056
113 pqc 057
114 classico 057
115 classico 058
116 pqc 058
117 classico 059
118 pqc 059
119 classico 060
120 pqc 060
121 classico 061
122 pqc 061
123 classico 062
124 pqc 062
125 classico 063
126 pqc 063
127 classico 064
128 pqc 064
129 classico 065
130 pqc 065
131 classico 066
132 pqc 066
133 classico 067
134 pqc 067
135 classico 068
136 pqc 068
137 classico 069
138 pqc 069
139 pqc 070
140 classico 070
141 classico 071
142 pqc 071
143 pqc 072
144 classico 072
145 classico 073
146 pqc 073
147 pqc 074
148 classico 074
149 pqc 075
150 classico 075
151 pqc 076
152 classico 076
153 classico 077
154 pqc 077
155 classico 078
156 pqc 078
157 pqc 079
158 classico 079
159 classico 080
160 pqc 080
161 pqc 081
162 classico 081
163 pqc 082
164 classico 082
165 classico 083
166 pqc 083
167 pqc 084
168 classico 084
169 pqc 085
170 classico 085
171 pqc 086
172 classico 086
173 pqc 087
174 classico 087
175 classico 088
176 pqc 088
177 pqc 089
178 classico 089
179 classico 090
180 pqc 090
181 pqc 091
182 classico 091
183 classico 092
184 pqc 092
185 classico 093
186 pqc 093
187 pqc 094
188 classico 094
189 classico 095
190 pqc 095
191 pqc 096
192 classico 096
193 classico 097
194 pqc 097
195 classico 098
196 pqc 098
197 pqc 099
198 classico 099
199 classico 100
200 pqc 100
ORDEM_FIXA

falha() { echo "ERRO: $*" >&2; exit 1; }
modo="${1:-simular}"
[[ "$modo" == simular || "$modo" == executar ]] || falha 'Uso: bash medir_sessao_servidor_unico.sh simular|executar'
[[ "${#PLANO[@]}" == "$TOTAL" ]] || falha 'plano incompleto'
declare -A cont=() vistos=()
idx=0
for linha in "${PLANO[@]}"; do
  idx=$((idx + 1))
  read -r ordem cenario rep <<< "$linha"
  [[ "$ordem" =~ ^[0-9]+$ && "$rep" =~ ^[0-9]{3}$ ]] || falha "Plano invalido: $linha"
  (( 10#$ordem == idx )) || falha "Ordem fora de sequencia: $linha"
  (( 10#$rep == (idx - 1) / 2 + 1 )) || falha "Repeticao fora do bloco: $linha"
  [[ "$cenario" == classico || "$cenario" == pqc ]] || falha "Cenario invalido: $linha"
  [[ -z "${vistos[$cenario/$rep]:-}" ]] || falha "Repeticao duplicada: $cenario/$rep"
  vistos[$cenario/$rep]=1
  cont[$cenario]=$(( ${cont[$cenario]:-0} + 1 ))
done
[[ "${cont[classico]}" == "$POR_CENARIO" && "${cont[pqc]}" == "$POR_CENARIO" ]] || falha 'distribuicao incorreta'

if [[ "$modo" == simular ]]; then
  printf 'Ordem | Cenario | Repeticao\n'
  for linha in "${PLANO[@]}"; do
    read -r ordem cenario rep <<< "$linha"
    printf '%3d | %-8s | %s\n' "$ordem" "$cenario" "$rep"
  done
  echo "Total: $TOTAL conexoes SSH ($POR_CENARIO classico, $POR_CENARIO PQC) no servidor $IP_SERVIDOR. Nenhuma conexao executada."
  exit 0
fi

[[ -x "$SSH_BIN" && -r "$SSH_KEY" ]] || falha 'SSH experimental ou chave indisponivel.'
[[ -n "${EPOCHREALTIME:-}" ]] || falha 'requer Bash >= 5.'
command -v flock >/dev/null || falha 'flock ausente.'
mkdir -p "$BASE/resultados"
exec 9>"$BASE/.medicao_sessao_ssh.lock"
flock -n 9 || falha 'ja existe uma medicao de sessao SSH ativa.'
ID="$(date -u +%Y%m%dT%H%M%SZ)_$$"
DIR="$BASE/resultados/ssh_sessao_servidor_unico_$ID"
mkdir "$DIR"
CSV="$DIR/resultados.csv"
META="$DIR/metadados.txt"
LOG_ERRO="$DIR/erro_ssh.log"
printf 'ordem,cenario,repeticao,tempo_sessao_ssh_ms,status,inicio_utc,kex_configurado\n' > "$CSV"
{
 echo 'metrica=duracao total da invocacao ssh para executar true remotamente'
 echo 'nao_mede=tempo exato de KEX; tempo isolado do handshake'
 echo 'arquitetura=servidor_unico; KEX escolhido somente pelo cliente'
 echo "data_utc=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
 echo "host=$(hostname)"
 echo "bash=$BASH_VERSION"
 echo "ssh=$($SSH_BIN -V 2>&1)"
 echo "ip_servidor=$IP_SERVIDOR porta=$PORTA"
 echo "kex_classico=$KEX_CLASSICO kex_pqc=$KEX_PQC"
 echo "intervalo_segundos=$INTERVALO_SEGUNDOS"
 echo 'plano=100 blocos de 2 operacoes; 1 classico + 1 PQC; ordem fixa'
 echo "script_sha256=$(sha256sum "$0" | cut -d' ' -f1)"
} > "$META"

selecionar() {
  local c="$1"
  if [[ "$c" == classico ]]; then KEX="$KEX_CLASSICO"; else KEX="$KEX_PQC"; fi
  REMOTO="$USUARIO@$IP_SERVIDOR"
  OPTS=(-F /dev/null -p "$PORTA" -i "$SSH_KEY"
    -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=10
    -o StrictHostKeyChecking=yes -o ControlMaster=no
    -o ControlPath=none -o ControlPersist=no
    -o "KexAlgorithms=$KEX")
}

# Pre-verificacao fora da coleta: confirma SSH e KEX negociado.
for c in classico pqc; do
  selecionar "$c"
  : > "$LOG_ERRO"
  "$SSH_BIN" -vv "${OPTS[@]}" -n "$REMOTO" true > /dev/null 2> "$LOG_ERRO" \
    || falha "pre-verificacao SSH falhou para $c. Log: $LOG_ERRO"
  grep -Fq "kex: algorithm: $KEX" "$LOG_ERRO" \
    || falha "nao foi possivel comprovar KEX $KEX para $c. Log: $LOG_ERRO"
  echo "SSH $c: autenticado e KEX $KEX confirmado."
done

# EPOCHREALTIME e relogio nao monotonico.
# Nao executar sincronizacao de horario nem alterar data durante a medicao.
for linha in "${PLANO[@]}"; do
  read -r ordem cenario rep <<< "$linha"
  selecionar "$cenario"
  sleep "$INTERVALO_SEGUNDOS"
  inicio_utc="$(date -u +%Y-%m-%dT%H:%M:%S.%3NZ)"
  t0="${EPOCHREALTIME//[.,]/}"
  if "$SSH_BIN" "${OPTS[@]}" -n "$REMOTO" true > /dev/null 2> "$LOG_ERRO"; then
    status=sucesso
  else
    status=falha
  fi
  t1="${EPOCHREALTIME//[.,]/}"
  duracao_us=$(( 10#$t1 - 10#$t0 ))
  (( duracao_us > 0 )) || falha "relogio alterado na ordem $ordem"
  printf -v tempo_ms '%d.%03d' "$((duracao_us/1000))" "$((duracao_us%1000))"
  printf '%s,%s,%s,%s,%s,%s,%s\n' "$ordem" "$cenario" "$rep" "$tempo_ms" "$status" "$inicio_utc" "$KEX" >> "$CSV"
  echo "[$ordem/$TOTAL] $cenario | $tempo_ms ms | $status"
  [[ "$status" == sucesso ]] || falha "SSH: $LOG_ERRO; CSV parcial: $CSV"
done
rm -f "$LOG_ERRO"
printf '\nCONCLUIDO: %d conexoes SSH. CSV: %s\n' "$TOTAL" "$CSV"
