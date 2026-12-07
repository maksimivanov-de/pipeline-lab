#!/usr/bin/env bash
set -euo pipefail
umask 077

project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
key_dir="$project_dir/.jcr-secrets"
key_file="$key_dir/master.key"

if [[ -L "$key_dir" || -L "$key_file" ]]; then
  printf '%s\n' 'Путь к локальному ключу JCR должен быть обычным каталогом и файлом.' >&2
  exit 1
fi

mkdir -p "$key_dir"
chmod 700 "$key_dir"

if [[ -e "$key_file" ]]; then
  if [[ ! -f "$key_file" ]] || ! grep -Eq '^[[:xdigit:]]{64}$' "$key_file"; then
    printf '%s\n' 'Локальный ключ JCR повреждён. Проверьте его до запуска Artifactory.' >&2
    exit 1
  fi
  printf '%s\n' 'Локальный ключ JCR уже существует.'
  exit 0
fi

temp_key="$(mktemp "$key_dir/.master.key.XXXXXXXX")"
trap 'rm -f -- "$temp_key"' EXIT
openssl rand -hex 32 > "$temp_key"

# Процессу JCR доступен только примонтированный файл. На хосте доступ
# к нему ограничивает родительский каталог с правами 700.
chmod 644 "$temp_key"
ln "$temp_key" "$key_file"
printf '%s\n' 'Локальный ключ JCR создан.'
