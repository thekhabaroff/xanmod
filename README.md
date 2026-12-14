# Установка XanMod

Скрипт добавляет репозиторий XanMod и устанавливает ядро, подходящее для процессора Debian или Ubuntu на архитектуре amd64.

## Установка одной командой

Нужны доступ к GitHub и репозиторию XanMod, права `sudo`, а также установленные `bash`, `curl`, `gpg` и `lsb_release`. Запустите в интерактивной SSH-сессии:

```bash
sudo bash -c 'script=$(curl -fsSL https://raw.githubusercontent.com/thekhabaroff/xanmod/master/xanmod.sh) || exit 1; [ -n "$script" ] || exit 1; bash -c "$script"'
```

Команда загружает скрипт в память и запускает его, не сохраняя `xanmod.sh` на сервере. Для работы ссылки файл `xanmod.sh` должен находиться в корне ветки `master` публичного репозитория `thekhabaroff/xanmod`.

Если APT необходимо использовать только по IPv4, запустите:

```bash
sudo bash -c 'script=$(curl -fsSL https://raw.githubusercontent.com/thekhabaroff/xanmod/master/xanmod.sh) || exit 1; [ -n "$script" ] || exit 1; bash -c "$script" _ --ipv4'
```

Скрипт автоматически определит уровень x86-64 и выберет пакет:

| Уровень процессора | Пакет |
| --- | --- |
| v3 или v4 | `linux-xanmod-edge-x64v3` |
| v2 | `linux-xanmod-edge-x64v2` |
| v1 | `linux-xanmod-lts-x64v1` |

После установки скрипт может предложить удалить остальные установленные образы ядер. Он сохранит работающее ядро и установленный образ XanMod, покажет план APT и запросит подтверждение. Заголовки и общие модули отдельно не удаляются. Новое ядро до перезагрузки ещё не проверено; если в GRUB закреплено другое ядро, перед подтверждением проверьте, что его нет в списке удаления. Для отказа от очистки введите `no`.

## После установки

Перезагрузите сервер:

```bash
sudo reboot
```

Подключитесь снова и проверьте загруженное ядро и настройки TCP:

```bash
uname -r
sysctl net.ipv4.tcp_available_congestion_control
sysctl net.ipv4.tcp_congestion_control
```

Проверка показывает доступные и выбранный алгоритмы TCP; сама по себе она не определяет версию BBR.
