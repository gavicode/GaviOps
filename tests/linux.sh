#!/usr/bin/env bash
# Testes dos scripts de linux/ com comandos de mentira (docker, df, systemctl...), sem tocar no host.
# shellcheck disable=SC2016  # o texto entre aspas simples vira o corpo dos comandos de mentira
set -euo pipefail

raiz="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
falhas=0

ok() {              # ok <descrição> <comando...>
  local nome="$1"; shift
  if "$@"; then echo "ok   $nome"; else echo "ERRO $nome"; falhas=$((falhas + 1)); fi
}
falso() {           # falso <pasta> <comando>: cria um comando de mentira com o texto da entrada padrão
  mkdir -p "$1"; { echo '#!/usr/bin/env bash'; cat; } > "$1/$2"; chmod +x "$1/$2"
}

# --- healthcheck-host.sh -----------------------------------------------------
b="$tmp/health"
falso "$b" df <<< 'printf "Filesystem 1024-blocks Used Available Capacity Mounted\n/dev/sda1 1 1 1 ${DISCO:-10}%% /\n"'
falso "$b" free <<< 'printf "       total used free shared buff available\nMem: 100 10 80 0 10 90\n"'
falso "$b" nproc <<< 'echo 4096'
falso "$b" systemctl <<< 'printf "%s\n" "${UNIT:-}"'
falso "$b" hostname <<< 'echo app-server'
falso "$b" docker <<'FIM'
case "$1 ${2:-}" in
  "ps -a") printf '%s\n' "${PARADO:-}" ;;
  "system df") echo "Build Cache 0B" ;;
  *) : ;;
esac
FIM
saude() { env PATH="$b:$PATH" "$@" bash "$raiz/linux/healthcheck-host.sh" --json; }
le() { python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["status"], len(d["findings"]), *d["findings"], sep="|")'; }

r=0; saida="$(saude A=1)" || r=$?
ok "host saudável sai com 0" test "$r" -eq 0
ok "host saudável em JSON" test "$(le <<< "$saida")" = "OK|0"
r=0; saida="$(saude DISCO=85)" || r=$?
ok "disco em 85% sai com 1" test "$r" -eq 1
r=0; saida="$(saude DISCO=95)" || r=$?
ok "disco em 95% sai com 2" test "$r" -eq 2
r=0; saida="$(saude 'UNIT=mnt-dados\x2dantigos.mount')" || r=$?
ok "barra invertida no nome não quebra o JSON" \
  test "$(le <<< "$saida")" = 'CRIT|1|CRIT: unit com falha: mnt-dados\x2dantigos.mount'
r=0; saida="$(saude 'PARADO=app|Exited (0) 2 hours ago')" || r=$?
ok "container que terminou bem não é problema" test "$r" -eq 0
r=0; saida="$(saude 'PARADO=app|Exited (1) 2 hours ago')" || r=$?
ok "container que caiu sai com 2" test "$r" -eq 2

# --- backup-postgres-docker.sh -----------------------------------------------
c="$tmp/backup"
falso "$c" docker <<'FIM'
case "$*" in
  *pg_isready*) exit 0 ;;
  *pg_dump*) [[ "${DUMP:-ok}" == falha ]] && exit 1; echo conteudo ;;
  *pg_restore*) cat >/dev/null; [[ "${DUMP:-ok}" == truncado ]] && exit 1; exit 0 ;;
esac
FIM
copia() {           # copia <pasta> [VARIAVEL=valor...]
  local pasta="$1"; shift
  env PATH="$c:$PATH" PG_CONTAINER=app-db PG_DATABASES=app BACKUP_DIR="$pasta" MIN_FREE_GB=0 "$@" \
    bash "$raiz/linux/backup-postgres-docker.sh" > "$tmp/log" 2>&1
}
quantos() { find "$1" -name '*.dump' | wc -l; }

ok "backup normal sai com 0" copia "$tmp/bk1"
ok "backup normal grava um dump" test "$(quantos "$tmp/bk1")" -eq 1
ok "o checksum confere" bash -c "sha256sum --quiet -c '$tmp'/bk1/app-db/*.sha256"

for caso in falha truncado; do
  mkdir -p "$tmp/$caso/app-db"
  touch -d '60 days ago' "$tmp/$caso/app-db/app-antigo.dump"
  r=0; copia "$tmp/$caso" DUMP="$caso" || r=$?
  ok "dump com $caso sai com 1" test "$r" -eq 1
  ok "dump com $caso não apaga o backup antigo" test "$(quantos "$tmp/$caso")" -eq 1
  ok "dump com $caso não deixa arquivo pela metade" test -z "$(find "$tmp/$caso" -name '*.partial')"
done
touch -d '60 days ago' "$tmp/bk1/app-db/app-antigo.dump"
sleep 1
copia "$tmp/bk1"
ok "backup que deu certo apaga o vencido" test ! -e "$tmp/bk1/app-db/app-antigo.dump"
copia "$tmp/bk1" OFFSITE_TARGET="$tmp/fora"
ok "copia para fora do host" test "$(quantos "$tmp/fora")" -ge 2

if (( falhas )); then echo "$falhas teste(s) com erro"; exit 1; fi
echo "todos os testes passaram"
