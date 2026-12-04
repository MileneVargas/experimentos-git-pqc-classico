#!/usr/bin/env bash
# TCC - Experimento Git | UM arquivo Bash autonomo para 600 operacoes Git via SSH.
# SERVIDOR UNICO (192.168.50.40)
# 100 repeticoes de cada operacao em cada cenario.
set -Eeuo pipefail
export LC_ALL=C
export GIT_TERMINAL_PROMPT=0
umask 077

BASE="$HOME/experimentos-tcc"
SSH_BIN="/home/tcc/oqs-openssh/bin/ssh"
SSH_KEY="/home/tcc/.ssh/id_ed25519_tcc"
SSH_PORT=2223
USUARIO=tcc
IP_SERVIDOR=192.168.50.40
KEX_CLASSICO=curve25519-sha256
KEX_PQC=mlkem768-sha256
# Raiz dos repositorios no servidor, cada cenario usa uma subpasta propria.
REPOS_SERVIDOR=/home/tcc/repos
TAMANHO_ARQUIVO=200000
TOTAL_OPERACOES=600
REPETICOES=100
# Identificador automatico sem numero fixo de execucao.
# Permite preservar o CSV de cada tentativa separadamente.
RODADA="rodada_$(date -u +%Y%m%dT%H%M%SZ)_$$"
SAIDA="$BASE/resultados/$RODADA/resultados.csv"
META="$(dirname "$SAIDA")/metadados.txt"
LOCK="$BASE/.experimento_git.lock"
# Pasta NOVA, separada da usada com os servidores antigos (.20 e .30).
WORK="$BASE/temporarios_servidor_unico"
DADOS="$BASE/dados/$RODADA"
INTERVALO_SEGUNDOS=2  # espera igual antes de cada Git, FORA da medicao
REDE_IFACE=enp0s8  # Interface Ethernet experimental da VM cliente
RX_FILE="/sys/class/net/$REDE_IFACE/statistics/rx_bytes"
TX_FILE="/sys/class/net/$REDE_IFACE/statistics/tx_bytes"
TIME_LOG="$(dirname "$SAIDA")/time_ultima_operacao.txt"
# Espaco minimo livre no cliente: 200 clones completos ficam guardados.
ESPACO_MINIMO_KB=$((8 * 1024 * 1024))
CABECALHO='ordem,operacao,cenario,repeticao,pasta,tempo_ms,status,commit,sha256,inicio_utc,cpu_percentual,memoria_max_kb,rx_bytes,tx_bytes'
# Git local sem manutencao/gc automatico (evita ruido dentro da janela medida).
GIT_LOCAL=(git -c gc.auto=0 -c maintenance.auto=false)
# Pasta usada por pull/push em cada repeticao (mesma nos dois cenarios).
PASTAS_CICLO=(tests examples src/flask docs)

# Ordem embutida neste arquivo, sem sorteio em tempo de execucao.
mapfile -t PLANO <<'PLANO_FIXO'
1 push classico 001 tests
2 pull classico 001 tests
3 push pqc 001 tests
4 clone pqc 001 -
5 pull pqc 001 tests
6 clone classico 001 -
7 push pqc 002 examples
8 clone pqc 002 -
9 pull classico 002 examples
10 clone classico 002 -
11 push classico 002 examples
12 pull pqc 002 examples
13 push classico 003 src/flask
14 clone classico 003 -
15 pull classico 003 src/flask
16 clone pqc 003 -
17 push pqc 003 src/flask
18 pull pqc 003 src/flask
19 clone pqc 004 -
20 pull pqc 004 docs
21 push classico 004 docs
22 clone classico 004 -
23 push pqc 004 docs
24 pull classico 004 docs
25 push classico 005 tests
26 pull classico 005 tests
27 clone classico 005 -
28 push pqc 005 tests
29 clone pqc 005 -
30 pull pqc 005 tests
31 push classico 006 examples
32 clone pqc 006 -
33 push pqc 006 examples
34 pull pqc 006 examples
35 clone classico 006 -
36 pull classico 006 examples
37 clone pqc 007 -
38 pull classico 007 src/flask
39 push classico 007 src/flask
40 clone classico 007 -
41 push pqc 007 src/flask
42 pull pqc 007 src/flask
43 clone classico 008 -
44 pull classico 008 docs
45 push classico 008 docs
46 pull pqc 008 docs
47 push pqc 008 docs
48 clone pqc 008 -
49 push classico 009 tests
50 pull pqc 009 tests
51 push pqc 009 tests
52 clone classico 009 -
53 pull classico 009 tests
54 clone pqc 009 -
55 push pqc 010 examples
56 pull classico 010 examples
57 clone pqc 010 -
58 pull pqc 010 examples
59 clone classico 010 -
60 push classico 010 examples
61 pull classico 011 src/flask
62 clone pqc 011 -
63 push classico 011 src/flask
64 clone classico 011 -
65 push pqc 011 src/flask
66 pull pqc 011 src/flask
67 push classico 012 docs
68 clone classico 012 -
69 pull pqc 012 docs
70 clone pqc 012 -
71 pull classico 012 docs
72 push pqc 012 docs
73 pull pqc 013 tests
74 clone pqc 013 -
75 push classico 013 tests
76 pull classico 013 tests
77 push pqc 013 tests
78 clone classico 013 -
79 pull classico 014 examples
80 clone pqc 014 -
81 push classico 014 examples
82 pull pqc 014 examples
83 clone classico 014 -
84 push pqc 014 examples
85 pull pqc 015 src/flask
86 push classico 015 src/flask
87 clone classico 015 -
88 push pqc 015 src/flask
89 clone pqc 015 -
90 pull classico 015 src/flask
91 push pqc 016 docs
92 pull classico 016 docs
93 clone pqc 016 -
94 pull pqc 016 docs
95 clone classico 016 -
96 push classico 016 docs
97 clone pqc 017 -
98 push pqc 017 tests
99 pull classico 017 tests
100 push classico 017 tests
101 pull pqc 017 tests
102 clone classico 017 -
103 push pqc 018 examples
104 clone classico 018 -
105 push classico 018 examples
106 pull pqc 018 examples
107 clone pqc 018 -
108 pull classico 018 examples
109 clone pqc 019 -
110 pull classico 019 src/flask
111 push classico 019 src/flask
112 clone classico 019 -
113 pull pqc 019 src/flask
114 push pqc 019 src/flask
115 clone classico 020 -
116 push pqc 020 docs
117 pull pqc 020 docs
118 clone pqc 020 -
119 pull classico 020 docs
120 push classico 020 docs
121 pull pqc 021 tests
122 push classico 021 tests
123 clone classico 021 -
124 push pqc 021 tests
125 clone pqc 021 -
126 pull classico 021 tests
127 clone classico 022 -
128 pull pqc 022 examples
129 push classico 022 examples
130 clone pqc 022 -
131 push pqc 022 examples
132 pull classico 022 examples
133 push pqc 023 src/flask
134 clone classico 023 -
135 push classico 023 src/flask
136 pull pqc 023 src/flask
137 clone pqc 023 -
138 pull classico 023 src/flask
139 push pqc 024 docs
140 clone classico 024 -
141 pull pqc 024 docs
142 clone pqc 024 -
143 pull classico 024 docs
144 push classico 024 docs
145 clone classico 025 -
146 push classico 025 tests
147 pull classico 025 tests
148 push pqc 025 tests
149 pull pqc 025 tests
150 clone pqc 025 -
151 push pqc 026 examples
152 pull pqc 026 examples
153 clone pqc 026 -
154 push classico 026 examples
155 pull classico 026 examples
156 clone classico 026 -
157 push classico 027 src/flask
158 pull pqc 027 src/flask
159 push pqc 027 src/flask
160 clone classico 027 -
161 pull classico 027 src/flask
162 clone pqc 027 -
163 push pqc 028 docs
164 clone classico 028 -
165 pull pqc 028 docs
166 clone pqc 028 -
167 push classico 028 docs
168 pull classico 028 docs
169 push pqc 029 tests
170 clone classico 029 -
171 pull pqc 029 tests
172 push classico 029 tests
173 pull classico 029 tests
174 clone pqc 029 -
175 push pqc 030 examples
176 pull pqc 030 examples
177 clone classico 030 -
178 pull classico 030 examples
179 clone pqc 030 -
180 push classico 030 examples
181 pull pqc 031 src/flask
182 clone classico 031 -
183 pull classico 031 src/flask
184 push classico 031 src/flask
185 clone pqc 031 -
186 push pqc 031 src/flask
187 clone classico 032 -
188 pull pqc 032 docs
189 push pqc 032 docs
190 clone pqc 032 -
191 pull classico 032 docs
192 push classico 032 docs
193 clone classico 033 -
194 push classico 033 tests
195 pull classico 033 tests
196 clone pqc 033 -
197 push pqc 033 tests
198 pull pqc 033 tests
199 clone pqc 034 -
200 push classico 034 examples
201 pull pqc 034 examples
202 clone classico 034 -
203 push pqc 034 examples
204 pull classico 034 examples
205 clone classico 035 -
206 pull classico 035 src/flask
207 push classico 035 src/flask
208 pull pqc 035 src/flask
209 clone pqc 035 -
210 push pqc 035 src/flask
211 clone pqc 036 -
212 pull pqc 036 docs
213 push pqc 036 docs
214 pull classico 036 docs
215 clone classico 036 -
216 push classico 036 docs
217 pull pqc 037 tests
218 push pqc 037 tests
219 clone classico 037 -
220 push classico 037 tests
221 clone pqc 037 -
222 pull classico 037 tests
223 clone classico 038 -
224 pull classico 038 examples
225 clone pqc 038 -
226 push classico 038 examples
227 pull pqc 038 examples
228 push pqc 038 examples
229 clone classico 039 -
230 push classico 039 src/flask
231 clone pqc 039 -
232 pull pqc 039 src/flask
233 push pqc 039 src/flask
234 pull classico 039 src/flask
235 clone pqc 040 -
236 pull pqc 040 docs
237 clone classico 040 -
238 push classico 040 docs
239 pull classico 040 docs
240 push pqc 040 docs
241 pull pqc 041 tests
242 clone classico 041 -
243 push classico 041 tests
244 clone pqc 041 -
245 pull classico 041 tests
246 push pqc 041 tests
247 clone classico 042 -
248 push classico 042 examples
249 clone pqc 042 -
250 pull classico 042 examples
251 push pqc 042 examples
252 pull pqc 042 examples
253 push pqc 043 src/flask
254 clone pqc 043 -
255 push classico 043 src/flask
256 pull pqc 043 src/flask
257 clone classico 043 -
258 pull classico 043 src/flask
259 push pqc 044 docs
260 pull pqc 044 docs
261 clone pqc 044 -
262 pull classico 044 docs
263 push classico 044 docs
264 clone classico 044 -
265 push classico 045 tests
266 clone pqc 045 -
267 pull classico 045 tests
268 push pqc 045 tests
269 clone classico 045 -
270 pull pqc 045 tests
271 push classico 046 examples
272 pull classico 046 examples
273 clone pqc 046 -
274 push pqc 046 examples
275 pull pqc 046 examples
276 clone classico 046 -
277 push classico 047 src/flask
278 clone classico 047 -
279 push pqc 047 src/flask
280 pull classico 047 src/flask
281 clone pqc 047 -
282 pull pqc 047 src/flask
283 push classico 048 docs
284 clone classico 048 -
285 pull pqc 048 docs
286 clone pqc 048 -
287 push pqc 048 docs
288 pull classico 048 docs
289 push pqc 049 tests
290 clone classico 049 -
291 pull classico 049 tests
292 clone pqc 049 -
293 pull pqc 049 tests
294 push classico 049 tests
295 clone pqc 050 -
296 pull pqc 050 examples
297 clone classico 050 -
298 push pqc 050 examples
299 pull classico 050 examples
300 push classico 050 examples
301 clone pqc 051 -
302 push pqc 051 src/flask
303 pull pqc 051 src/flask
304 push classico 051 src/flask
305 clone classico 051 -
306 pull classico 051 src/flask
307 push classico 052 docs
308 clone pqc 052 -
309 pull pqc 052 docs
310 push pqc 052 docs
311 pull classico 052 docs
312 clone classico 052 -
313 push pqc 053 tests
314 clone classico 053 -
315 push classico 053 tests
316 pull classico 053 tests
317 clone pqc 053 -
318 pull pqc 053 tests
319 clone classico 054 -
320 pull classico 054 examples
321 push pqc 054 examples
322 pull pqc 054 examples
323 clone pqc 054 -
324 push classico 054 examples
325 pull classico 055 src/flask
326 clone classico 055 -
327 push classico 055 src/flask
328 pull pqc 055 src/flask
329 push pqc 055 src/flask
330 clone pqc 055 -
331 pull pqc 056 docs
332 push classico 056 docs
333 clone classico 056 -
334 pull classico 056 docs
335 push pqc 056 docs
336 clone pqc 056 -
337 pull classico 057 tests
338 push classico 057 tests
339 clone classico 057 -
340 push pqc 057 tests
341 pull pqc 057 tests
342 clone pqc 057 -
343 push pqc 058 examples
344 pull pqc 058 examples
345 clone pqc 058 -
346 push classico 058 examples
347 clone classico 058 -
348 pull classico 058 examples
349 push pqc 059 src/flask
350 clone classico 059 -
351 pull classico 059 src/flask
352 push classico 059 src/flask
353 pull pqc 059 src/flask
354 clone pqc 059 -
355 pull classico 060 docs
356 clone pqc 060 -
357 push pqc 060 docs
358 pull pqc 060 docs
359 clone classico 060 -
360 push classico 060 docs
361 pull pqc 061 tests
362 clone pqc 061 -
363 push classico 061 tests
364 pull classico 061 tests
365 clone classico 061 -
366 push pqc 061 tests
367 pull pqc 062 examples
368 push pqc 062 examples
369 clone pqc 062 -
370 pull classico 062 examples
371 clone classico 062 -
372 push classico 062 examples
373 pull classico 063 src/flask
374 clone classico 063 -
375 push classico 063 src/flask
376 clone pqc 063 -
377 push pqc 063 src/flask
378 pull pqc 063 src/flask
379 push classico 064 docs
380 pull classico 064 docs
381 clone pqc 064 -
382 pull pqc 064 docs
383 push pqc 064 docs
384 clone classico 064 -
385 pull pqc 065 tests
386 clone classico 065 -
387 push pqc 065 tests
388 clone pqc 065 -
389 pull classico 065 tests
390 push classico 065 tests
391 clone pqc 066 -
392 push pqc 066 examples
393 clone classico 066 -
394 pull classico 066 examples
395 push classico 066 examples
396 pull pqc 066 examples
397 clone pqc 067 -
398 push classico 067 src/flask
399 clone classico 067 -
400 pull classico 067 src/flask
401 push pqc 067 src/flask
402 pull pqc 067 src/flask
403 push pqc 068 docs
404 clone pqc 068 -
405 pull pqc 068 docs
406 push classico 068 docs
407 clone classico 068 -
408 pull classico 068 docs
409 push classico 069 tests
410 clone classico 069 -
411 pull classico 069 tests
412 push pqc 069 tests
413 pull pqc 069 tests
414 clone pqc 069 -
415 pull pqc 070 examples
416 push pqc 070 examples
417 clone classico 070 -
418 push classico 070 examples
419 clone pqc 070 -
420 pull classico 070 examples
421 clone classico 071 -
422 pull pqc 071 src/flask
423 push classico 071 src/flask
424 pull classico 071 src/flask
425 clone pqc 071 -
426 push pqc 071 src/flask
427 clone classico 072 -
428 pull classico 072 docs
429 push pqc 072 docs
430 clone pqc 072 -
431 push classico 072 docs
432 pull pqc 072 docs
433 push classico 073 tests
434 pull classico 073 tests
435 clone pqc 073 -
436 pull pqc 073 tests
437 clone classico 073 -
438 push pqc 073 tests
439 clone classico 074 -
440 pull classico 074 examples
441 push pqc 074 examples
442 pull pqc 074 examples
443 clone pqc 074 -
444 push classico 074 examples
445 clone classico 075 -
446 pull pqc 075 src/flask
447 clone pqc 075 -
448 push pqc 075 src/flask
449 pull classico 075 src/flask
450 push classico 075 src/flask
451 clone classico 076 -
452 push classico 076 docs
453 clone pqc 076 -
454 pull classico 076 docs
455 push pqc 076 docs
456 pull pqc 076 docs
457 clone classico 077 -
458 pull classico 077 tests
459 push pqc 077 tests
460 pull pqc 077 tests
461 push classico 077 tests
462 clone pqc 077 -
463 push pqc 078 examples
464 clone pqc 078 -
465 pull classico 078 examples
466 clone classico 078 -
467 pull pqc 078 examples
468 push classico 078 examples
469 pull classico 079 src/flask
470 push pqc 079 src/flask
471 clone pqc 079 -
472 pull pqc 079 src/flask
473 push classico 079 src/flask
474 clone classico 079 -
475 pull classico 080 docs
476 push classico 080 docs
477 clone classico 080 -
478 pull pqc 080 docs
479 push pqc 080 docs
480 clone pqc 080 -
481 push classico 081 tests
482 clone pqc 081 -
483 pull classico 081 tests
484 clone classico 081 -
485 push pqc 081 tests
486 pull pqc 081 tests
487 push pqc 082 examples
488 pull classico 082 examples
489 clone pqc 082 -
490 pull pqc 082 examples
491 push classico 082 examples
492 clone classico 082 -
493 pull pqc 083 src/flask
494 push classico 083 src/flask
495 pull classico 083 src/flask
496 clone classico 083 -
497 push pqc 083 src/flask
498 clone pqc 083 -
499 pull classico 084 docs
500 push pqc 084 docs
501 clone pqc 084 -
502 push classico 084 docs
503 pull pqc 084 docs
504 clone classico 084 -
505 pull classico 085 tests
506 push classico 085 tests
507 clone classico 085 -
508 push pqc 085 tests
509 clone pqc 085 -
510 pull pqc 085 tests
511 push pqc 086 examples
512 clone pqc 086 -
513 push classico 086 examples
514 pull classico 086 examples
515 clone classico 086 -
516 pull pqc 086 examples
517 clone pqc 087 -
518 push pqc 087 src/flask
519 pull classico 087 src/flask
520 push classico 087 src/flask
521 pull pqc 087 src/flask
522 clone classico 087 -
523 push pqc 088 docs
524 clone classico 088 -
525 push classico 088 docs
526 pull classico 088 docs
527 clone pqc 088 -
528 pull pqc 088 docs
529 clone classico 089 -
530 push pqc 089 tests
531 pull classico 089 tests
532 clone pqc 089 -
533 pull pqc 089 tests
534 push classico 089 tests
535 pull classico 090 examples
536 push classico 090 examples
537 pull pqc 090 examples
538 clone classico 090 -
539 push pqc 090 examples
540 clone pqc 090 -
541 pull classico 091 src/flask
542 clone pqc 091 -
543 pull pqc 091 src/flask
544 push classico 091 src/flask
545 clone classico 091 -
546 push pqc 091 src/flask
547 pull classico 092 docs
548 push pqc 092 docs
549 clone classico 092 -
550 push classico 092 docs
551 pull pqc 092 docs
552 clone pqc 092 -
553 pull pqc 093 tests
554 clone classico 093 -
555 push pqc 093 tests
556 pull classico 093 tests
557 push classico 093 tests
558 clone pqc 093 -
559 pull classico 094 examples
560 push classico 094 examples
561 clone pqc 094 -
562 pull pqc 094 examples
563 clone classico 094 -
564 push pqc 094 examples
565 clone classico 095 -
566 push classico 095 src/flask
567 clone pqc 095 -
568 pull pqc 095 src/flask
569 push pqc 095 src/flask
570 pull classico 095 src/flask
571 push classico 096 docs
572 pull classico 096 docs
573 push pqc 096 docs
574 clone classico 096 -
575 pull pqc 096 docs
576 clone pqc 096 -
577 pull pqc 097 tests
578 push classico 097 tests
579 pull classico 097 tests
580 clone classico 097 -
581 push pqc 097 tests
582 clone pqc 097 -
583 pull pqc 098 examples
584 push pqc 098 examples
585 clone classico 098 -
586 pull classico 098 examples
587 clone pqc 098 -
588 push classico 098 examples
589 clone classico 099 -
590 pull pqc 099 src/flask
591 push pqc 099 src/flask
592 clone pqc 099 -
593 pull classico 099 src/flask
594 push classico 099 src/flask
595 pull pqc 100 docs
596 clone pqc 100 -
597 pull classico 100 docs
598 push classico 100 docs
599 clone classico 100 -
600 push pqc 100 docs
PLANO_FIXO

CURRENT='validacao'
CSV_ATIVO=0
INICIO_UTC=''
# Trava vale para executar; simular nao toca no ambiente.
falha() {
  echo "ERRO [$CURRENT]: $*" >&2
  if (( CSV_ATIVO )); then
    echo "CSV parcial preservado: $SAIDA. Nao repita a operacao sem verificar o estado Git." >&2
  fi
  exit 1
}
modo="${1:-simular}"
[[ "$modo" == simular || "$modo" == preparar || "$modo" == executar ]] || falha "Use: $0 simular|preparar|executar"
[[ "${#PLANO[@]}" -eq "$TOTAL_OPERACOES" ]] || falha "Plano nao possui $TOTAL_OPERACOES operacoes"

# Validacao estrutural do plano (blocos, sequencia, pastas coerentes).
declare -A contagem=() visto=()
anterior=''; idx=0
for registro in "${PLANO[@]}"; do
  idx=$((idx + 1))
  read -r ordem op cenario rep pasta <<< "$registro"
  [[ "$ordem" =~ ^[0-9]+$ && "$rep" =~ ^[0-9]{3}$ ]] || falha "Plano invalido: $registro"
  (( 10#$ordem == idx )) || falha "Ordem fora de sequencia: $registro"
  (( 10#$rep == (idx - 1) / 6 + 1 )) || falha "Repeticao fora do bloco esperado: $registro"
  [[ "$op" == clone || "$op" == pull || "$op" == push ]] || falha "Operacao invalida: $op"
  [[ "$cenario" == classico || "$cenario" == pqc ]] || falha "Cenario invalido: $cenario"
  [[ "$anterior" != "$op" ]] || falha "Operacoes iguais consecutivas: $op"
  anterior="$op"
  if [[ "$op" == clone ]]; then
    [[ "$pasta" == '-' ]] || falha "Clone nao usa pasta: $registro"
  else
    esperada="${PASTAS_CICLO[$(( (10#$rep - 1) % 4 ))]}"
    [[ "$pasta" == "$esperada" ]] || falha "Pasta invalida (esperada $esperada): $registro"
  fi
  chave="$op/$cenario/$rep"
  [[ -z "${visto[$chave]:-}" ]] || falha "Repeticao duplicada: $chave"
  visto[$chave]=1
  c="$op/$cenario"; contagem[$c]=$(( ${contagem[$c]:-0} + 1 ))
done
for op in clone pull push; do
  for cenario in classico pqc; do
    [[ ${contagem[$op/$cenario]:-0} -eq "$REPETICOES" ]] || falha "Contagem incorreta: $op/$cenario"
  done
done
if [[ "$modo" == simular ]]; then
  printf 'EXPERIMENTO GIT: ORDEM PREDEFINIDA (nenhum Git executado)\n'
  printf 'Servidor unico: %s:%s | KEX escolhido pelo cliente\n' "$IP_SERVIDOR" "$SSH_PORT"
  printf 'Ordem | Operacao | Cenario | Repeticao | Pasta\n'
  for registro in "${PLANO[@]}"; do
    read -r ordem op cenario rep pasta <<< "$registro"
    printf '%3d | %-5s | %-8s | %s | %s\n' "$ordem" "$op" "$cenario" "$rep" "$pasta"
  done
  printf 'Total: %d operacoes, %d por combinacao. Nenhuma operacao Git executada.\n' "$TOTAL_OPERACOES" "$REPETICOES"
  exit 0
fi

CURRENT='pre-requisitos'
command -v git > /dev/null || falha 'Comando ausente: git'
[[ -x "$SSH_BIN" ]] || falha "Cliente OQS SSH ausente: $SSH_BIN"
[[ -r "$SSH_KEY" ]] || falha "Chave SSH ausente: $SSH_KEY"

# Nao habilita multiplexacao: nova conexao SSH por operacao Git.
# O UNICO parametro que muda entre os cenarios e o KexAlgorithms do cliente
# (e a subpasta dos repositorios no servidor).
selecionar_cenario() {
  local c="$1"
  if [[ "$c" == classico ]]; then KEX="$KEX_CLASSICO"; else KEX="$KEX_PQC"; fi
  REPO_CLONE="$REPOS_SERVIDOR/$c/flask.git"
  REPO_PULL="$REPOS_SERVIDOR/$c/flask-pull.git"
  REPO_PUSH="$REPOS_SERVIDOR/$c/flask-push.git"
  PREP_PULL="$REPOS_SERVIDOR/$c/flask-pull-preparacao"
  # Um unico KexAlgorithms: se o algoritmo nao for negociado, a conexao FALHA
  # (nao ha fallback silencioso para outro KEX).
  SSH_OPTS=(-F /dev/null -p "$SSH_PORT" -i "$SSH_KEY"
    -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=10
    -o ServerAliveInterval=15 -o ServerAliveCountMax=4
    -o StrictHostKeyChecking=yes -o ControlMaster=no -o ControlPath=none
    -o ControlPersist=no -o "KexAlgorithms=$KEX")
  # O Git interpreta GIT_SSH_COMMAND como uma linha de comando.
  printf -v GIT_SSH_COMMAND '%q ' "$SSH_BIN" "${SSH_OPTS[@]}"
  export GIT_SSH_COMMAND
  REMOTO="$USUARIO@$IP_SERVIDOR"
}
ssh_sem_entrada() { "$SSH_BIN" "${SSH_OPTS[@]}" -n "$REMOTO" "$@"; }
ssh_com_entrada() { "$SSH_BIN" "${SSH_OPTS[@]}" -T "$REMOTO" "$@"; }
url_remota() { printf 'ssh://%s@%s:%s%s' "$USUARIO" "$IP_SERVIDOR" "$SSH_PORT" "$1"; }

# Confirma, com ssh -v, que o algoritmo negociado e exatamente o pedido.
confirmar_kex() {
  local saida
  saida="$("$SSH_BIN" "${SSH_OPTS[@]}" -v -n "$REMOTO" true 2>&1)" || falha "SSH indisponivel com $KEX: $saida"
  [[ "$saida" == *"kex: algorithm: $KEX"* ]] || falha "Servidor nao negociou $KEX"
}

# ---------------------------------------------------------------------------
# MODO PREPARAR: cria os 4 repositorios locais (pull e push classico, e pull e pushpqc)
# a partir do servidor unico. Executar UMA vez, antes da primeira rodada.
# Nunca apaga nem sobrescreve nada: se a pasta existir, para.
# ---------------------------------------------------------------------------
if [[ "$modo" == preparar ]]; then
  CURRENT='preparar'
  mkdir -p "$WORK"
  for c in classico pqc; do
    selecionar_cenario "$c"
    confirmar_kex
    echo "KEX $KEX confirmado no servidor $IP_SERVIDOR:$SSH_PORT"
    for op in pull push; do
      repo="$WORK/${op}_${c}"
      alvo="$REPO_PULL"; if [[ "$op" == push ]]; then alvo="$REPO_PUSH"; fi
      [[ ! -e "$repo" ]] || falha "Ja existe: $repo (renomeie ou confira antes de preparar de novo)"
      "${GIT_LOCAL[@]}" clone --quiet "$(url_remota "$alvo")" "$repo"
      git -C "$repo" config user.name 'TCC Cliente'
      git -C "$repo" config user.email 'tcc@cliente.local'
      git -C "$repo" config gc.auto 0
      git -C "$repo" config maintenance.auto false
      echo "Criado: $repo"
    done
  done
  echo 'Preparacao concluida. Agora rode: bash experimento_git.sh simular, depois executar.'
  exit 0
fi

# ---------------------------------------------------------------------------
# MODO EXECUTAR
# ---------------------------------------------------------------------------
[[ -n "${EPOCHREALTIME:-}" ]] || falha 'Requer Bash >= 5.0 (variavel EPOCHREALTIME)'
for cmd in sha256sum stat head sleep wc tail cut awk sort flock date df; do
  command -v "$cmd" > /dev/null || falha "Comando ausente: $cmd"
done
[[ -d "$WORK" ]] || falha "Pasta de repositorios locais ausente: $WORK (rode antes: bash $0 preparar)"
[[ -x /usr/bin/time ]] || falha 'Instale GNU time: sudo apt install time'
[[ -r "$RX_FILE" && -r "$TX_FILE" ]] || falha "Contadores de rede indisponiveis em $REDE_IFACE"
livre_kb="$(df -Pk "$BASE" | awk 'NR == 2 { print $4 }')"
(( livre_kb >= ESPACO_MINIMO_KB )) || falha "Pouco espaco livre em $BASE: ${livre_kb} KB (minimo ${ESPACO_MINIMO_KB} KB)"
# Impede duas instancias simultaneas, inclusive se o arquivo CSV ainda nao existe.
mkdir -p "$BASE"
exec 9>"$LOCK"
flock -n 9 || falha "Outra execucao esta em andamento: $LOCK"

# Toda tentativa inicia na operacao 1. Nao ha recuperacao automatica.
[[ ! -e "$SAIDA" ]] || falha "Arquivo ja existente; nao sobrescrevo: $SAIDA"
[[ ! -e "$DADOS" ]] || falha "Pasta de dados ja existe: $DADOS"

# Mede um comando Git com CPU/memoria via GNU time e bytes da interface.
# A criacao dos commits permanece fora da janela medida.
# O tempo total inclui a pequena sobrecarga de iniciar /usr/bin/time.
medir_git() {
  local rx_antes rx_depois tx_antes tx_depois
  read -r rx_antes < "$RX_FILE"
  read -r tx_antes < "$TX_FILE"
  inicio=${EPOCHREALTIME//[.,]/}
  /usr/bin/time -v -o "$TIME_LOG" "$@"
  fim=${EPOCHREALTIME//[.,]/}
  read -r rx_depois < "$RX_FILE"
  read -r tx_depois < "$TX_FILE"
  RX_BYTES=$((rx_depois - rx_antes))
  TX_BYTES=$((tx_depois - tx_antes))
  (( RX_BYTES >= 0 && TX_BYTES >= 0 )) || falha 'Contadores de rede foram reiniciados durante a operacao'
  read -r CPU_PERCENTUAL MEMORIA_MAX_KB < <(
    awk -F: '
      /Percent of CPU this job got/ {
        cpu=$2; gsub(/^[[:space:]]+|[[:space:]]+$/, "", cpu); sub(/%$/, "", cpu)
      }
      /Maximum resident set size \(kbytes\)/ {
        mem=$2; gsub(/[[:space:]]/, "", mem)
      }
      END { print cpu, mem }
    ' "$TIME_LOG"
  )
  [[ "$CPU_PERCENTUAL" =~ ^[0-9]+([.][0-9]+)?$ ]] || falha "CPU nao identificada em $TIME_LOG"
  [[ "$MEMORIA_MAX_KB" =~ ^[0-9]+$ ]] || falha "Pico de memoria nao identificado em $TIME_LOG"
  rm -f -- "$TIME_LOG"
}

gerar_dado() {
  local arquivo="$1"
  if [[ ! -e "$arquivo" ]]; then
    # Escrita atomica: um arquivo parcial nunca fica com o nome final.
    head -c "$TAMANHO_ARQUIVO" /dev/urandom > "$arquivo.tmp"
    mv "$arquivo.tmp" "$arquivo"
  fi
  [[ $(stat -c %s "$arquivo") -eq "$TAMANHO_ARQUIVO" ]] || falha "Tamanho de dado incorreto: $arquivo"
}

# Confere alinhamento LOCAL x REMOTO antes de produzir resultados.
CURRENT='verificacao inicial'
echo "Verificando servidor unico $IP_SERVIDOR, os dois KEX e os quatro repositorios locais..."
clone_head_referencia=''
for c in classico pqc; do
  selecionar_cenario "$c"
  confirmar_kex
  echo "  $c: KEX $KEX negociado"
  ssh_sem_entrada "test -d '$PREP_PULL/.git' -a -d '$REPO_CLONE' -a -d '$REPO_PULL' -a -d '$REPO_PUSH'" || falha "Repositorio no servidor nao encontrado: $c"
  head_clone="$(ssh_sem_entrada "git --git-dir='$REPO_CLONE' rev-parse refs/heads/main")"
  if [[ -z "$clone_head_referencia" ]]; then
    clone_head_referencia="$head_clone"
  else
    [[ "$head_clone" == "$clone_head_referencia" ]] || falha 'Repositorios clone dos dois cenarios nao estao na mesma revisao'
  fi
  for op in pull push; do
    repo="$WORK/${op}_${c}"
    alvo="$REPO_PULL"; if [[ "$op" == push ]]; then alvo="$REPO_PUSH"; fi
    [[ -d "$repo/.git" ]] || falha "Repositorio local ausente: $repo (rode: bash $0 preparar)"
    [[ "$(git -C "$repo" branch --show-current)" == main ]] || falha "Branch nao e main: $repo"
    [[ -z "$(git -C "$repo" status --porcelain)" ]] || falha "Repositorio com modificacoes: $repo"
    origem="$(git -C "$repo" remote get-url origin)"
    [[ "$origem" == "$(url_remota "$alvo")" ]] || falha "origin de $repo nao aponta para $(url_remota "$alvo") (origin=$origem)"
    if [[ "$op" == push ]]; then
      [[ -n "$(git -C "$repo" config user.email || true)" && -n "$(git -C "$repo" config user.name || true)" ]] || falha "Identidade Git (user.name/user.email) ausente em $repo"
    fi
    "${GIT_LOCAL[@]}" -C "$repo" fetch --quiet origin main
    [[ "$(git -C "$repo" rev-list --left-right --count HEAD...origin/main)" == $'0\t0' ]] || falha "Repositorio local e remoto fora de sincronia: $repo (reconcilie antes de continuar)"
  done
  ssh_sem_entrada "test \"\$(git -C '$PREP_PULL' rev-parse HEAD)\" = \"\$(git --git-dir='$REPO_PULL' rev-parse refs/heads/main)\"" || falha "Worktree preparacao pull dessincronizada: $c"
  ssh_sem_entrada "test -n \"\$(git -C '$PREP_PULL' config user.email)\" -a -n \"\$(git -C '$PREP_PULL' config user.name)\"" || falha "Identidade Git ausente em $PREP_PULL ($c)"
  autogc="$(ssh_sem_entrada "git --git-dir='$REPO_PUSH' config --get receive.autogc || true")"
  [[ "$autogc" == false ]] || echo "AVISO ($c): receive.autogc != false em $REPO_PUSH; o gc automatico do servidor pode inflar tempos de push." >&2
done
servidor_info="$(ssh_sem_entrada 'echo "$(hostname) | $(uname -srm) | $(git --version)"')"
ntp="$(timedatectl show -p NTPSynchronized --value 2> /dev/null || true)"
[[ "$ntp" == yes ]] || echo "AVISO: sincronizacao NTP nao confirmada neste cliente (valor: '${ntp:-indisponivel}')." >&2

# Criar uma unica saida CSV (e um diretorio interno de dados sinteticos).
mkdir -p "$(dirname "$SAIDA")"
mkdir -p "$(dirname "$DADOS")"
mkdir "$DADOS"
printf '%s\n' "$CABECALHO" > "$SAIDA"
{
  echo "execucao=$RODADA"
  echo "inicio_utc=$(date -u +%FT%TZ)"
  echo "host=$(hostname)"
  echo "kernel=$(uname -srm)"
  echo "bash=$BASH_VERSION"
  echo "git=$(git --version)"
  echo "ssh=$("$SSH_BIN" -V 2>&1 || true)"
  echo "script_sha256=$(sha256sum "$0" | cut -d' ' -f1)"
  echo "arquitetura=servidor_unico ip_servidor=$IP_SERVIDOR porta=$SSH_PORT"
  echo "servidor=$servidor_info"
  echo "kex_classico=$KEX_CLASSICO kex_pqc=$KEX_PQC (escolhido somente pelo cliente)"
  echo "repos_servidor=$REPOS_SERVIDOR/<cenario>"
  echo "operacoes=$TOTAL_OPERACOES repeticoes_por_combinacao=$REPETICOES"
  echo "intervalo_s=$INTERVALO_SEGUNDOS tamanho_arquivo=$TAMANHO_ARQUIVO"
  echo "interface_medida=$REDE_IFACE"
  echo 'cpu_memoria=/usr/bin/time -v; CPU e pico RSS do Git e processos filhos'
  echo 'rx_tx=variacao dos contadores da interface; inclui eventual trafego concorrente'
  echo 'tempo_ms=tempo de parede incluindo pequena sobrecarga do GNU time'
  echo "commit_referencia_clone=$clone_head_referencia"
  echo "ntp_sincronizado=${ntp:-indisponivel}"
} > "$META"
CSV_ATIVO=1

on_erro() {
  local exit_code="$?"
  # Em subshell ($(...)), deixa o shell principal reportar uma unica vez.
  if [[ "$BASHPID" != "$$" ]]; then return 0; fi
  trap - ERR
  printf '\nERRO durante: %s (codigo %s)\n' "$CURRENT" "$exit_code" >&2
  printf 'Execucao interrompida. CSV parcial preservado: %s\n' "$SAIDA" >&2
  printf 'Para reiniciar do zero, confira e sincronize os repositorios Git antes de uma nova tentativa.\n' >&2
  exit "$exit_code"
}
trap on_erro ERR

for registro in "${PLANO[@]}"; do
  read -r ordem op c rep pasta <<< "$registro"
  CURRENT="ordem=$ordem operacao=$op cenario=$c repeticao=$rep"
  selecionar_cenario "$c"
  echo "[$ordem/$TOTAL_OPERACOES] $op | $c ($KEX) | repeticao $rep"
  hash='-'; commit='-'; arquivo=''; destino=''
  if [[ "$op" != clone ]]; then
    arquivo="$DADOS/${op}_${rep}.bin"
    gerar_dado "$arquivo"
    hash="$(sha256sum "$arquivo")"; hash="${hash%% *}"
    destino="$pasta/tcc_${op}_${RODADA}_${rep}.bin"
  fi

  # Relogio: $EPOCHREALTIME (sem fork de "date" dentro da janela medida), em us.
  case "$op" in
    clone)
      destino_clone="$WORK/clone_${c}_${RODADA}_${rep}"
      [[ ! -e "$destino_clone" ]] || falha "Clone anterior existe: $destino_clone"
      url="$(url_remota "$REPO_CLONE")"
      sleep "$INTERVALO_SEGUNDOS"
      INICIO_UTC="$(date -u +%Y-%m-%dT%H:%M:%S.%3NZ)"
      medir_git "${GIT_LOCAL[@]}" clone --quiet "$url" "$destino_clone"
      commit="$(git -C "$destino_clone" rev-parse HEAD)"
      [[ "$commit" == "$clone_head_referencia" ]] || falha 'Clone recebeu um commit diferente da referencia'
      ;;
    pull)
      # Preparar exatamente 1 novo commit no servidor (fora do tempo Git pull).
      repo="$WORK/pull_${c}"
      [[ ! -e "$repo/$destino" ]] || falha "Arquivo ja existe no pull: $destino"
      temporario="/home/tcc/.tcc_${RODADA}_pull_${c}_${rep}.bin"
      # Recebe o MESMO dado aleatorio usado pelo outro cenario desta repeticao.
      ssh_com_entrada "cat > '$temporario'" < "$arquivo"
      ssh_com_entrada "bash -s -- '$destino' '$temporario' '$hash' '$rep' '$PREP_PULL' '$REPO_PULL'" <<'REMOTO_PULL'
set -euo pipefail
die() { echo "REMOTO: $*" >&2; exit 1; }
rel="$1"; tmp="$2"; esperado="$3"; rep="$4"; prep="$5"; bare="$6"
[[ -f "$tmp" ]] || die "temporario ausente: $tmp"
[[ ! -e "$prep/$rel" ]] || die "arquivo ja existe na preparacao: $rel"
[[ "$(sha256sum "$tmp" | cut -d' ' -f1)" == "$esperado" ]] || die "hash do temporario difere do esperado"
[[ "$(git -C "$prep" rev-parse HEAD)" == "$(git --git-dir="$bare" rev-parse refs/heads/main)" ]] || die "preparacao fora de sincronia com o bare"
mkdir -p "$(dirname "$prep/$rel")"
mv "$tmp" "$prep/$rel"
git -C "$prep" add -- "$rel"
git -c gc.auto=0 -C "$prep" commit -q -m "TCC ${rep}: pull"
git -c gc.auto=0 -C "$prep" push -q "$bare" HEAD:refs/heads/main
REMOTO_PULL
      remoto_head="$(ssh_sem_entrada "git --git-dir='$REPO_PULL' rev-parse refs/heads/main")"
      sleep "$INTERVALO_SEGUNDOS"
      INICIO_UTC="$(date -u +%Y-%m-%dT%H:%M:%S.%3NZ)"
      medir_git "${GIT_LOCAL[@]}" -C "$repo" pull --quiet --ff-only origin main
      commit="$(git -C "$repo" rev-parse HEAD)"
      [[ "$commit" == "$remoto_head" ]] || falha 'Pull nao recebeu o commit esperado'
      [[ -f "$repo/$destino" ]] || falha 'Pull nao recebeu o arquivo esperado'
      recebido="$(sha256sum "$repo/$destino")"; recebido="${recebido%% *}"
      [[ "$recebido" == "$hash" ]] || falha 'Arquivo recebido com hash diferente'
      ;;
    push)
      # Preparar exatamente 1 novo commit no CLIENTE (fora do tempo Git push).
      repo="$WORK/push_${c}"
      [[ ! -e "$repo/$destino" ]] || falha "Arquivo ja existe no push: $destino"
      [[ -z "$(git -C "$repo" status --porcelain)" ]] || falha "Push com modificacoes locais: $repo"
      [[ "$(git -C "$repo" rev-list --left-right --count HEAD...origin/main)" == $'0\t0' ]] || falha "Push fora de sincronia: $repo"
      mkdir -p "$(dirname "$repo/$destino")"
      cp "$arquivo" "$repo/$destino"
      git -C "$repo" add -- "$destino"
      git -c gc.auto=0 -C "$repo" commit -q -m "TCC ${rep}: push"
      commit="$(git -C "$repo" rev-parse HEAD)"
      [[ "$(git -C "$repo" rev-list --left-right --count HEAD...origin/main)" == $'1\t0' ]] || falha "Push nao tem exatamente 1 commit"
      sleep "$INTERVALO_SEGUNDOS"
      INICIO_UTC="$(date -u +%Y-%m-%dT%H:%M:%S.%3NZ)"
      medir_git "${GIT_LOCAL[@]}" -C "$repo" push --quiet origin main
      remoto_head="$(git -C "$repo" ls-remote origin refs/heads/main)"
      remoto_head="${remoto_head%%$'\t'*}"
      [[ "$remoto_head" == "$commit" ]] || falha 'Push nao chegou ao servidor'
      recebido="$(sha256sum "$repo/$destino")"; recebido="${recebido%% *}"
      [[ "$recebido" == "$hash" ]] || falha 'Arquivo do push alterado'
      ;;
  esac

  # Duracao em microssegundos -> ms com 3 casas. O relogio deve permanecer estavel.
  duracao_us=$((10#$fim - 10#$inicio))
  (( duracao_us > 0 )) || falha "Duracao invalida em $CURRENT"
  printf -v ms '%d.%03d' "$((duracao_us/1000))" "$((duracao_us%1000))"
  printf '%s,%s,%s,%s,%s,%s,sucesso,%s,%s,%s,%s,%s,%s,%s\n' \
    "$ordem" "$op" "$c" "$rep" "$pasta" "$ms" "$commit" "$hash" "$INICIO_UTC" \
    "$CPU_PERCENTUAL" "$MEMORIA_MAX_KB" "$RX_BYTES" "$TX_BYTES" >> "$SAIDA"
  echo "  Tempo: $ms ms | CPU: $CPU_PERCENTUAL% | Memoria: $MEMORIA_MAX_KB KB | RX: $RX_BYTES B | TX: $TX_BYTES B | sucesso"
done
trap - ERR
CURRENT='resumo'

# Resumo rapido apenas para conferencia (a analise estatistica fica a seu cargo).
printf '\nResumo (ms): operacao/cenario | n | mediana | media\n'
for op in clone pull push; do
  for cen in classico pqc; do
    awk -F, -v o="$op" -v c="$cen" 'NR > 1 && $2 == o && $3 == c { print $6 }' "$SAIDA" | sort -n |
      awk -v k="$op/$cen" '{ a[NR] = $1; s += $1 }
        END { if (NR) printf "  %-14s | %3d | %9.3f | %9.3f\n", k, NR, (NR % 2 ? a[(NR+1)/2] : (a[NR/2] + a[NR/2+1]) / 2), s / NR }'
  done
done
printf '\nEXPERIMENTO CONCLUIDO: %d operacoes; resultados em %s\n' "$TOTAL_OPERACOES" "$SAIDA"
