#!/usr/bin/env python3
"""Instrumenta somente /home/tcc/openssh-kex/kex.c, preservando SSH original."""
from pathlib import Path
import re

source = Path('/home/tcc/openssh-kex/kex.c')
if not source.is_file():
    raise SystemExit(f'ERRO: arquivo não encontrado: {source}')
original = source.read_text()
if 'TCC_KEX_INITIAL_MS=' in original:
    raise SystemExit('ERRO: instrumentação já presente; nada foi alterado.')
if source.with_name('kex.c.antes_instrumentacao_tcc').exists():
    raise SystemExit('ERRO: backup já existente; confira antes de prosseguir.')

code = original

def replace_one(pattern, replacement, text, msg, flags=re.MULTILINE):
    result, count = re.subn(pattern, replacement, text, count=1, flags=flags)
    if count != 1:
        raise RuntimeError(f'Ponto não encontrado: {msg}. Nenhum arquivo foi gravado.')
    return result

code = replace_one(r'^(\s*#include\s+"kex\.h"\s*)$',
                   lambda m: '#include <time.h>\n#include <stdio.h>\n' + m.group(1),
                   code, 'includes')
code = replace_one(r'^(\s*static\s+int\s+kex_input_newkeys\s*\(\s*int\s*,\s*uint32_t\s*,\s*struct\s+ssh\s*\*\s*\)\s*;)',
                   lambda m: '/* TCC: intervalo da negociação KEX inicial no cliente. */\n'
                             'static struct timespec tcc_kex_begin;\n'
                             'static int tcc_kex_begin_valid = 0;\n\n' + m.group(1),
                   code, 'protótipo kex_input_newkeys')

# Delimitar funções para nunca instrumentar outra operação de envio.
start_match = re.search(r'(?m)^kex_send_kexinit\s*\(\s*struct\s+ssh\s*\*\s*ssh\s*\)\s*\n\{', code)
end_match = re.search(r'(?m)^kex_input_kexinit\s*\(', code)
if not start_match or not end_match or end_match.start() <= start_match.start():
    raise SystemExit('ERRO: não foi possível delimitar kex_send_kexinit; nada alterado.')
segment = code[start_match.start():end_match.start()]
pattern = r'(?m)^(?P<indent>[ \t]*)if\s*\(\s*\(r\s*=\s*sshpkt_start\s*\(\s*ssh\s*,\s*SSH2_MSG_KEXINIT\s*\)\s*\)\s*!=\s*0\s*\|\|'

def add_begin(m):
    indent = m.group('indent')
    block = (f'{indent}if (!kex->server && (kex->flags & KEX_INITIAL) &&\n'
             f'{indent}    !tcc_kex_begin_valid &&\n'
             f'{indent}    clock_gettime(CLOCK_MONOTONIC, &tcc_kex_begin) == 0)\n'
             f'{indent}        tcc_kex_begin_valid = 1;\n')
    return block + m.group(0)
segment = replace_one(pattern, add_begin, segment, 'início KEXINIT')
code = code[:start_match.start()] + segment + code[end_match.start():]

start_match = re.search(r'(?m)^kex_input_newkeys\s*\(\s*int\s+type\s*,', code)
end_match = re.search(r'(?m)^kex_send_kexinit\s*\(', code)
if not start_match or not end_match or end_match.start() <= start_match.start():
    raise SystemExit('ERRO: não foi possível delimitar kex_input_newkeys; nada alterado.')
segment = code[start_match.start():end_match.start()]
pattern = r'(?m)^(?P<indent>[ \t]*)if\s*\(\s*\(r\s*=\s*ssh_set_newkeys\s*\(\s*ssh\s*,\s*MODE_IN\s*\)\s*\)\s*!=\s*0\s*\)\s*\n[ \t]*return\s+r\s*;'

def add_end(m):
    ind = m.group('indent')
    return (m.group(0) + '\n' +
            f'{ind}if (initial && !kex->server && tcc_kex_begin_valid) {{\n'
            f'{ind}        struct timespec tcc_kex_end;\n'
            f'{ind}        if (clock_gettime(CLOCK_MONOTONIC, &tcc_kex_end) == 0) {{\n'
            f'{ind}                double tcc_ms =\n'
            f'{ind}                    (double)(tcc_kex_end.tv_sec - tcc_kex_begin.tv_sec) * 1000.0 +\n'
            f'{ind}                    (double)(tcc_kex_end.tv_nsec - tcc_kex_begin.tv_nsec) / 1000000.0;\n'
            f'{ind}                fprintf(stderr, "TCC_KEX_INITIAL_MS=%.3f\\n", tcc_ms);\n'
            f'{ind}        }}\n'
            f'{ind}        tcc_kex_begin_valid = 0;\n'
            f'{ind}}}')
segment = replace_one(pattern, add_end, segment, 'término NEWKEYS')
code = code[:start_match.start()] + segment + code[end_match.start():]

backup = source.with_name('kex.c.antes_instrumentacao_tcc')
backup.write_text(original)
source.write_text(code)
print('Instrumentação inserida em:', source)
print('Backup:', backup)
print('SSH original em /home/tcc/oqs-openssh/bin/ssh preservado.')
