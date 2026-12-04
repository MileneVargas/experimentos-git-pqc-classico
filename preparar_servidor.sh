#!/usr/bin/env bash
# Preparacao do SERVIDOR UNICO (VM nova, Ubuntu Server, usuario tcc).
# Objetivo: um unico sshd que ACEITA curve25519-sha256 e mlkem768-sha256.

set -Eeuo pipefail
export LC_ALL=C
umask 022

USUARIO=tcc
HOME_TCC=/home/tcc
IP_ESPERADO=192.168.50.40
PORTA=2223
FONTE="$HOME_TCC/openssh"
PREFIXO="$HOME_TCC/oqs-openssh"
OQS_OPENSSH_URL=https://github.com/open-quantum-safe/openssh.git
OQS_OPENSSH_REF="${OQS_OPENSSH_REF:-OQS-v10}"
LIBOQS_REF="${LIBOQS_REF:-0.16.0}"
CONFIG="$PREFIXO/sshd_config_tcc"
HOSTKEY="$PREFIXO/ssh_host_ed25519_key_tcc"
PIDFILE="$PREFIXO/sshd_tcc.pid"
REPOS="$HOME_TCC/repos"
FLASK_URL="${FLASK_URL:-https://github.com/MileneVargas/flask.git}"
FLASK_COMMIT="${FLASK_COMMIT:-d73fa1cdcbd8b1465c151db8924ba58b1dd14e35}"
KEX_ACEITOS=curve25519-sha256,mlkem768-sha256
# Ferramentas usadas SO para compilar; o sshd pronto nao depende delas.
PACOTES_COMPILACAO=(autoconf automake cmake gcc libtool libssl-dev make ninja-build zlib1g-dev pkg-config)
# Lista (visivel) dos pacotes que ESTE script instalou; o modo limpar usa ela.
LISTA_INSTALADOS="$HOME_TCC/pacotes_instalados_para_compilar.txt"
MODO="${1:-}"
CHAVE_CLIENTE="${2:-}"

falha() { echo "ERRO: $*" >&2; exit 1; }
etapa() { printf '\n==== %s ====\n' "$*"; }
instalado() { dpkg-query -W -f='${Status}' "$1" 2> /dev/null | grep -q 'install ok installed'; }

[[ "$MODO" == instalar || "$MODO" == limpar ]] || falha "Use: bash $0 instalar [chave.pub] | bash $0 limpar"
[[ "$(id -un)" == "$USUARIO" ]] || falha "Rode como usuario $USUARIO (sem sudo na frente; o script pede sudo quando precisa)"
[[ "$HOME" == "$HOME_TCC" ]] || falha "HOME inesperado: $HOME"

# ---------------------------------------------------------------------------
# MODO LIMPAR: rodar DEPOIS que o instalar terminou e o sshd funcionou.
# ---------------------------------------------------------------------------
if [[ "$MODO" == limpar ]]; then
  etapa 'Conferencia antes de limpar'
  [[ -x "$PREFIXO/sbin/sshd" ]] || falha "sshd nao encontrado em $PREFIXO; nada sera removido"
  sudo "$PREFIXO/sbin/sshd" -t -f "$CONFIG" || falha 'sshd_config invalido; nada sera removido'
  echo "sshd instalado e configuracao valida."

  etapa 'Remover ferramentas de compilacao'
  if [[ -s "$LISTA_INSTALADOS" ]]; then
    mapfile -t remover < "$LISTA_INSTALADOS"
    echo "Pacotes que este script instalou: ${remover[*]}"
    echo 'O apt vai mostrar a lista completa (com dependencias) e pedir confirmacao.'
    sudo apt-get purge --autoremove "${remover[@]}"
  else
    echo 'Nenhum pacote registrado; nada a remover.'
  fi

  etapa 'Codigo-fonte'
  if [[ -d "$FONTE" ]]; then
    echo "Pasta de codigo-fonte: $FONTE ($(du -sh "$FONTE" | cut -f1))"
    echo "O sshd usado no experimento fica em $PREFIXO e NAO depende desta pasta."
    read -r -p 'Apagar a pasta do codigo-fonte? Digite s para sim: ' resposta
    if [[ "$resposta" == s ]]; then
      rm -rf -- "$FONTE"
      echo 'Codigo-fonte apagado.'
    else
      echo 'Codigo-fonte mantido.'
    fi
  else
    echo 'Pasta de codigo-fonte nao existe.'
  fi

  etapa 'Teste final'
  "$PREFIXO/bin/ssh" -Q kex | grep -qx 'mlkem768-sha256' || falha 'ssh deixou de funcionar apos a limpeza'
  sudo "$PREFIXO/sbin/sshd" -t -f "$CONFIG" || falha 'sshd deixou de funcionar apos a limpeza'
  echo 'sshd e ssh continuam funcionando. Limpeza concluida.'
  exit 0
fi

etapa '0. Rede'
if ip -4 -o addr show | grep -q " $IP_ESPERADO/"; then
  echo "IP $IP_ESPERADO configurado."
else
  echo "AVISO: o IP $IP_ESPERADO ainda nao aparece nesta VM. Configure a rede (netplan) antes do experimento." >&2
fi

etapa '1. Dependencias'
sudo apt-get update
# Registra quais ferramentas de compilacao ainda NAO existiam, para o modo limpar.
novos=()
for p in "${PACOTES_COMPILACAO[@]}"; do
  instalado "$p" || novos+=("$p")
done
if (( ${#novos[@]} )); then
  touch "$LISTA_INSTALADOS"
  printf '%s\n' "${novos[@]}" >> "$LISTA_INSTALADOS"
  sort -u -o "$LISTA_INSTALADOS" "$LISTA_INSTALADOS"
fi
echo "Ferramentas novas registradas em $LISTA_INSTALADOS: ${novos[*]:-nenhuma}"
sudo apt-get install -y "${PACOTES_COMPILACAO[@]}"
# git e iproute2 ficam no servidor: o experimento usa git nos repositorios.
sudo apt-get install -y git iproute2

etapa '2. Usuario de separacao de privilegios do sshd'
sudo mkdir -p -m 0755 /var/empty
if ! getent group sshd > /dev/null; then sudo groupadd sshd; fi
if ! id sshd > /dev/null 2>&1; then
  sudo useradd -g sshd -c 'sshd privsep' -d /var/empty -s /bin/false sshd
fi
echo 'Usuario sshd e /var/empty ok.'

etapa '3. liboqs + OQS-OpenSSH'
if [[ -x "$PREFIXO/sbin/sshd" && -x "$PREFIXO/bin/ssh-keygen" ]]; then
  echo "Ja compilado em $PREFIXO; etapa pulada."
else
  [[ ! -e "$FONTE" ]] || falha "$FONTE existe mas $PREFIXO/sbin/sshd nao. Confira a pasta antes de continuar."
  git clone "$OQS_OPENSSH_URL" "$FONTE"
  git -C "$FONTE" checkout --quiet "$OQS_OPENSSH_REF"
  (
    cd "$FONTE"
    env LIBOQS_BRANCH="$LIBOQS_REF" ./oqs-scripts/clone_liboqs.sh
    ./oqs-scripts/build_liboqs.sh
    env INSTALL_PREFIX="$PREFIXO" ./oqs-scripts/build_openssh.sh
  )
fi
[[ -x "$PREFIXO/sbin/sshd" ]] || falha "sshd nao encontrado em $PREFIXO/sbin"
echo "OQS-OpenSSH commit: $(git -C "$FONTE" rev-parse HEAD)"
echo "liboqs commit:      $(git -C "$FONTE/oqs-scripts/tmp/liboqs" rev-parse HEAD 2> /dev/null || echo 'nao encontrado')"
"$PREFIXO/bin/ssh" -V
"$PREFIXO/bin/ssh" -Q kex | grep -qx 'curve25519-sha256' || falha 'Build sem curve25519-sha256'
"$PREFIXO/bin/ssh" -Q kex | grep -qx 'mlkem768-sha256' || falha 'Build sem mlkem768-sha256'
echo 'Os dois algoritmos estao disponiveis no build.'

etapa '4. Chave de host e sshd_config minimo'
if [[ ! -e "$HOSTKEY" ]]; then
  sudo "$PREFIXO/bin/ssh-keygen" -q -t ed25519 -N '' -C 'tcc-servidor-unico' -f "$HOSTKEY"
fi
if [[ ! -e "$CONFIG" ]]; then
  sudo tee "$CONFIG" > /dev/null << CONFIG_SSHD
# sshd do TCC: servidor unico. Aceita os dois KEX; o cliente escolhe qual usar.
Port $PORTA
HostKey $HOSTKEY
KexAlgorithms $KEX_ACEITOS
PubkeyAuthentication yes
PasswordAuthentication no
KbdInteractiveAuthentication no
AuthorizedKeysFile .ssh/authorized_keys
PidFile $PIDFILE
CONFIG_SSHD
else
  echo "Mantido o arquivo existente: $CONFIG"
fi
sudo "$PREFIXO/sbin/sshd" -t -f "$CONFIG" || falha "sshd_config invalido: $CONFIG"
kex_efetivo="$(sudo "$PREFIXO/sbin/sshd" -T -f "$CONFIG" | awk 'tolower($1) == "kexalgorithms" { print $2 }')"
[[ "$kex_efetivo" == "$KEX_ACEITOS" ]] || falha "KexAlgorithms efetivo inesperado: $kex_efetivo"
echo "KexAlgorithms aceitos pelo servidor: $kex_efetivo"

etapa '5. Chave publica do cliente'
mkdir -p -m 0700 "$HOME_TCC/.ssh"
touch "$HOME_TCC/.ssh/authorized_keys"
chmod 0600 "$HOME_TCC/.ssh/authorized_keys"
if [[ -n "$CHAVE_CLIENTE" ]]; then
  [[ -r "$CHAVE_CLIENTE" ]] || falha "Arquivo de chave nao encontrado: $CHAVE_CLIENTE"
  linha="$(head -n 1 "$CHAVE_CLIENTE")"
  if grep -qxF "$linha" "$HOME_TCC/.ssh/authorized_keys"; then
    echo 'Chave do cliente ja autorizada.'
  else
    printf '%s\n' "$linha" >> "$HOME_TCC/.ssh/authorized_keys"
    echo 'Chave do cliente adicionada.'
  fi
fi
if [[ ! -s "$HOME_TCC/.ssh/authorized_keys" ]]; then
  echo 'AVISO: authorized_keys vazio. Cole nele o conteudo de /home/tcc/.ssh/id_ed25519_tcc.pub do cliente.' >&2
fi

etapa '6. Repositorios Flask (um conjunto por cenario)'
if [[ -e "$REPOS" ]]; then
  echo "$REPOS ja existe; etapa pulada (nada foi alterado)."
else
  mkdir -p "$REPOS"
  origem="$REPOS/flask-origem.git"
  git clone --quiet --bare --no-tags --single-branch --branch main "$FLASK_URL" "$origem"
  git --git-dir="$origem" cat-file -e "${FLASK_COMMIT}^{commit}" 2> /dev/null \
    || falha "Commit $FLASK_COMMIT nao existe em $FLASK_URL (ajuste FLASK_URL ou FLASK_COMMIT)"
  git --git-dir="$origem" update-ref refs/heads/main "$FLASK_COMMIT"
  git --git-dir="$origem" symbolic-ref HEAD refs/heads/main
  # Remove objetos posteriores ao commit de referencia e deixa um pacote unico.
  git --git-dir="$origem" reflog expire --expire=now --all
  git --git-dir="$origem" gc --quiet --prune=now
  git --git-dir="$origem" config gc.auto 0
  for c in classico pqc; do
    mkdir "$REPOS/$c"
    for nome in flask.git flask-pull.git flask-push.git; do
      cp -a "$origem" "$REPOS/$c/$nome"
      git --git-dir="$REPOS/$c/$nome" config gc.auto 0
      git --git-dir="$REPOS/$c/$nome" config receive.autogc false
    done
    prep="$REPOS/$c/flask-pull-preparacao"
    git clone --quiet "$REPOS/$c/flask-pull.git" "$prep"
    git -C "$prep" config user.name 'TCC Servidor'
    git -C "$prep" config user.email 'tcc@servidor.local'
    git -C "$prep" config gc.auto 0
    echo "Repositorios de $c prontos em $REPOS/$c"
  done
fi
for c in classico pqc; do
  h="$(git --git-dir="$REPOS/$c/flask.git" rev-parse refs/heads/main)"
  echo "  $c/flask.git main = $h"
done

etapa '7. Iniciar sshd na porta '"$PORTA"
if sudo ss -tlnp | grep -q ":$PORTA "; then
  echo "A porta $PORTA ja esta em uso (sshd ja iniciado?):"
  sudo ss -tlnp | grep ":$PORTA "
else
  sudo "$PREFIXO/sbin/sshd" -f "$CONFIG"
  sleep 1
  sudo ss -tlnp | grep ":$PORTA " || falha "sshd nao esta escutando na porta $PORTA"
fi

etapa 'PRONTO'
echo 'Impressao digital da chave de host (confira no cliente):'
"$PREFIXO/bin/ssh-keygen" -lf "$HOSTKEY.pub"
cat << FIM

Para remover as ferramentas de compilacao (depois de testar a conexao do cliente):
  bash preparar_servidor.sh limpar

Depois de reiniciar a VM, o sshd experimental precisa ser iniciado de novo:
  sudo $PREFIXO/sbin/sshd -f $CONFIG
  sudo ss -tlnp | grep $PORTA

No CLIENTE (192.168.50.10):
  1) Se ja existir entrada antiga para [$IP_ESPERADO]:$PORTA no known_hosts, remova:
       ssh-keygen -R '[$IP_ESPERADO]:$PORTA'
  2) Registre a chave nova e confira se a impressao digital bate com a de cima:
       ssh-keyscan -p $PORTA -t ed25519 $IP_ESPERADO >> ~/.ssh/known_hosts
       ssh-keygen -lF '[$IP_ESPERADO]:$PORTA'
  3) bash experimento_git.sh preparar
  4) bash experimento_git.sh simular
  5) bash experimento_git.sh executar
FIM
