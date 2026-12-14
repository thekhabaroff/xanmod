#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Использование: sudo bash xanmod.sh [--ipv4]
               bash xanmod.sh --check

Устанавливает подходящий вариант ядра XanMod для Debian/Ubuntu на x86-64.
--ipv4  Принудительно использовать IPv4 при обращении APT к репозиториям.
--check Проверить ядро и настройки TCP после перезагрузки.
EOF
}

cleanup_old_kernels() {
  local running depends installed item candidate target='' current_image=''
  local status name simulation line action planned matched answer
  local -a candidates=()

  running=$(uname -r)
  if ! depends=$(dpkg-query -W -f='${Depends}' "$package") ||
     ! installed=$(dpkg-query -W -f='${db:Status-Status}\t${binary:Package}\n'); then
    echo 'Не удалось прочитать список установленных пакетов; очистка пропущена.' >&2
    return 0
  fi

  # Метапакет XanMod указывает конкретный установленный образ ядра.
  for item in $depends; do
    item=${item%,}
    if [[ $item =~ ^linux-image-[0-9][a-zA-Z0-9.+~-]*$ && $item == *xanmod* ]]; then
      if [[ -n $target ]]; then
        echo 'Не удалось однозначно определить новый образ; очистка пропущена.' >&2
        return 0
      fi
      target=$item
    fi
  done
  if [[ -z $target ]]; then
    echo 'Не удалось определить новый образ XanMod; очистка пропущена.' >&2
    return 0
  fi

  local target_installed=0
  while IFS=$'\t' read -r status name; do
    [[ $status == installed ]] || continue
    name=${name%%:*}
    [[ $name == "$target" ]] && target_installed=1
    if [[ $name == "linux-image-$running" || $name == "linux-image-unsigned-$running" ]]; then
      current_image=$name
    fi
  done <<< "$installed"
  if [[ -z $current_image || $target_installed -ne 1 || $current_image == "$target" ]]; then
    echo 'Не удалось подтвердить два разных установленных ядра; очистка пропущена.' >&2
    return 0
  fi

  while IFS=$'\t' read -r status name; do
    [[ $status == installed ]] || continue
    name=${name%%:*}
    if [[ $name =~ ^linux-image-(unsigned-)?[0-9][a-zA-Z0-9.+~-]*$ &&
          $name != "$current_image" && $name != "$target" ]]; then
      candidates+=("$name")
    fi
  done <<< "$installed"
  if (( ${#candidates[@]} == 0 )); then
    echo 'Других установленных образов ядра для удаления нет.'
    return 0
  fi

  echo "Будут сохранены: $current_image и $target"
  echo 'Проверка плана удаления APT:'
  if ! simulation=$(LC_ALL=C apt-get -s -o APT::Get::AutomaticRemove=false purge "${candidates[@]}"); then
    echo 'Не удалось проверить план APT; очистка пропущена.' >&2
    return 0
  fi
  printf '%s\n' "$simulation"
  local removed_count=0
  while IFS= read -r line; do
    action=${line%% *}
    case "$action" in
      Remv|Purg)
        planned=${line#* }
        planned=${planned%% *}
        planned=${planned%%:*}
        matched=0
        for candidate in "${candidates[@]}"; do
          [[ $planned == "$candidate" ]] && matched=1
        done
        if (( ! matched )); then
          echo "APT предлагает удалить дополнительный пакет $planned; очистка отменена." >&2
          return 0
        fi
        ((removed_count += 1))
        ;;
      Inst|Conf)
        echo 'APT предлагает дополнительные изменения; очистка отменена.' >&2
        return 0
        ;;
    esac
  done <<< "$simulation"
  if (( removed_count != ${#candidates[@]} )); then
    echo 'План APT не соответствует списку образов; очистка отменена.' >&2
    return 0
  fi

  echo 'Новое ядро ещё не проверено загрузкой. Если в GRUB закреплено другое ядро, оно может быть удалено.'
  read -r -p 'Удалить перечисленные старые образы? Введите yes для подтверждения: ' answer || return 0
  if [[ $answer != yes ]]; then
    echo 'Очистка отменена.'
    return 0
  fi
  apt-get -o APT::Get::AutomaticRemove=false purge "${candidates[@]}"
}
# Конец очистки ядер

apt_options=()
case "${1:-}" in
  --help|-h) usage; exit 0 ;;
  --check)
    uname -r
    sysctl net.ipv4.tcp_available_congestion_control
    sysctl net.ipv4.tcp_congestion_control
    exit 0
    ;;
  --ipv4) apt_options=(-o Acquire::ForceIPv4=true) ;;
  '') ;;
  *) usage >&2; exit 1 ;;
esac
if (( $# > 1 )); then
  usage >&2
  exit 1
fi

if [[ $(uname -s) != Linux || $EUID -ne 0 ]]; then
  echo 'Запустите установку от root на Linux: sudo bash xanmod.sh' >&2
  exit 1
fi

for command in apt-get awk curl dpkg gpg install lsb_release mktemp; do
  if ! command -v "$command" >/dev/null 2>&1; then
    echo "Не найдена необходимая команда: $command" >&2
    exit 1
  fi
done
if [[ $(dpkg --print-architecture) != amd64 ]]; then
  echo 'Поддерживается только архитектура amd64 (x86-64).' >&2
  exit 1
fi

temp_dir=$(mktemp -d)
trap 'rm -rf -- "$temp_dir"' EXIT

echo 'Проверка уровня поддержки x86-64:'
curl -fsSL https://dl.xanmod.org/check_x86-64_psabi.sh -o "$temp_dir/check.awk"
# Проверка XanMod возвращает ненулевой код даже при успешном определении CPU.
cpu_result=$(awk -f "$temp_dir/check.awk") || true
if [[ ! $cpu_result =~ ^CPU[[:space:]]supports[[:space:]]x86-64-v[1-4]$ ]]; then
  echo 'Не удалось определить уровень поддержки x86-64.' >&2
  exit 1
fi
echo "$cpu_result"

case "${cpu_result##*v}" in
  3|4) package=linux-xanmod-edge-x64v3 ;;
  2) package=linux-xanmod-edge-x64v2 ;;
  1) package=linux-xanmod-lts-x64v1 ;;
esac
echo "Выбран пакет: $package"

codename=$(lsb_release -sc)
if [[ ! $codename =~ ^[a-zA-Z0-9][a-zA-Z0-9.-]*$ ]]; then
  echo 'Не удалось определить кодовое имя дистрибутива.' >&2
  exit 1
fi

curl -fsSL https://dl.xanmod.org/archive.key -o "$temp_dir/archive.key"
gpg --dearmor --batch --yes -o "$temp_dir/xanmod.gpg" "$temp_dir/archive.key"
install -m 0755 -d /etc/apt/keyrings
install -m 0644 "$temp_dir/xanmod.gpg" /etc/apt/keyrings/xanmod-archive-keyring.gpg
cat > /etc/apt/sources.list.d/xanmod-release.sources <<EOF
Types: deb
URIs: https://deb.xanmod.org
Suites: $codename
Components: main
Signed-By: /etc/apt/keyrings/xanmod-archive-keyring.gpg
EOF

apt-get "${apt_options[@]}" update
apt-get "${apt_options[@]}" install -y "$package"

echo
cleanup_old_kernels
echo
echo 'Установка завершена. Для загрузки нового ядра перезагрузите сервер: sudo reboot'
echo 'После перезагрузки выполните: bash xanmod.sh --check'
