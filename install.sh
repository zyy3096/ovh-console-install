#!/usr/bin/env bash
# OVH Console | Linux | AGPL-3.0 | gokele/ovh + private changes
# Use the public release's asset IDs. Never embed credentials in this script.
set -Eeuo pipefail
umask 077
base='https://api.github.com/repositories/1516949782/releases/assets'
release='0.4.46-8a63c0d'

die() { printf '安装已停止，%s\n' "$*" >&2; exit 1; }
usage() {
    cat <<'HELP'
OVH Console 一键安装
  --port 端口      默认 20000
  --bind 内网IPv4  默认 127.0.0.1，只能在本机或通过反向代理访问
  --name 容器名    默认 ovh-console，数据卷为 容器名-data
  --source         仅下载本版对应源码和 AGPL 许可证
  --help           查看用法
新装 Debian / Ubuntu 无 Docker 时自动安装系统的 docker.io 包。
已存在的同名容器或数据卷不会被替换或启动。
HELP
}
download() {
    local file=$1 hash=$2 asset=$1
    if [[ $base == https://api.github.com/repositories/*/releases/assets ]]; then
        case "$file" in
            source.tar.gz) asset='966404832' ;;
            image-amd64.tar.gz) asset='966401990' ;;
            image-arm64.tar.gz) asset='966404812' ;;
            *) die '未知文件。' ;;
        esac
    fi
    if command -v curl >/dev/null; then
        curl -qfsSL --proto '=https' --proto-redir '=https' -H 'Accept: application/octet-stream' \
            --connect-timeout 15 --max-time 600 --retry 2 -o "$tmp/$file" "$base/$asset"
    elif command -v wget >/dev/null; then
        wget -q --header='Accept: application/octet-stream' -T 45 -t 3 -O "$tmp/$file" "$base/$asset"
    else
        die '需要 curl 或 wget。'
    fi
    (cd "$tmp" && printf '%s  %s\n' "$hash" "$file" | sha256sum -c - >/dev/null) || die '下载文件校验失败。'
}
private_ipv4() {
    local a b c d part
    [[ $1 =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] || return 1
    IFS=. read -r a b c d <<< "$1"
    for part in "$a" "$b" "$c" "$d"; do
        [[ $part == 0 || $part != 0* ]] && (( part <= 255 )) || return 1
    done
    (( a == 127 || a == 10 || (a == 192 && b == 168) || (a == 172 && b >= 16 && b <= 31) ))
}
admin() {
    if (( EUID == 0 )); then "$@"; else
        command -v sudo >/dev/null || die '请使用 root 执行或配置 sudo。'
        sudo -- "$@"
    fi
}
setup_docker() {
    if ! command -v docker >/dev/null; then
        [[ -r /etc/os-release ]] && grep -Eq '^ID="?(debian|ubuntu)"?$' /etc/os-release ||
            die '当前发行版请先安装 Docker Engine。'
        command -v apt-get >/dev/null && command -v systemctl >/dev/null || die '请先安装 Docker Engine。'
        echo '正在从系统软件源安装 Docker…'
        admin apt-get update
        admin env DEBIAN_FRONTEND=noninteractive apt-get --no-remove -y install docker.io
        admin systemctl enable --now docker
    fi
    [[ -z ${DOCKER_HOST:-} || $DOCKER_HOST == unix://* ]] || die '请使用本地 Docker。'
    docker_cmd=(docker)
    if ! docker info >/dev/null 2>&1; then
        (( EUID != 0 )) || die 'Docker 未运行，请先检查服务。'
        docker_cmd=(admin docker)
        engine info >/dev/null || die '无法访问 Docker。'
    fi
    if [[ -z ${DOCKER_HOST:-} ]]; then
        [[ $(engine context inspect --format '{{.Endpoints.docker.Host}}') == unix://* ]] || die '请选择本地 Docker 上下文。'
    fi
}
engine() { "${docker_cmd[@]}" "$@"; }
main() {
    local bind=127.0.0.1 port=20000 name=ovh-console source_only=0 arch hash image expected volume existing data id
    while (( $# )); do
        case "$1" in
            --help|-h) usage; return 0 ;;
            --source) source_only=1; shift ;;
            --bind|--name|--port)
                (( $# >= 2 )) || die "$1 缺少参数。"
                case "$1" in --bind) bind=$2 ;; --name) name=$2 ;; --port) port=$2 ;; esac
                shift 2 ;;
            *) die '未知参数，使用 --help 查看用法。' ;;
        esac
    done
    [[ $base == https://* ]] || die '请使用已发布的安装脚本。'
    command -v sha256sum >/dev/null || die '需要 sha256sum。'
    tmp=$(mktemp -d)
    trap 'rm -rf -- "$tmp"' EXIT
    if (( source_only )); then
        download source.tar.gz 'da5982ec97d2833a8db50729dad95ce2a20b05622603c7861a451f49240786e2'
        local dest="ovh-console-$release-source.tar.gz"
        (set -C; cat "$tmp/source.tar.gz" > "$dest") || die '无法保存源码，请检查文件是否已经存在。'
        printf '源码和许可证已保存至 %s\n' "$dest"
        return 0
    fi
    [[ $(uname -s) == Linux ]] || die '仅支持 Linux。'
    [[ $name =~ ^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,62}$ ]] || die '容器名无效。'
    [[ $port =~ ^[1-9][0-9]{0,4}$ ]] && (( port <= 65535 )) || die '端口须在 1 到 65535 之间。'
    private_ipv4 "$bind" || die '为保护首次设置，仅允许本机或内网 IPv4 地址。'
    case "$(uname -m)" in
        x86_64|amd64) arch=amd64; hash='403815396f1a1fc2d08aa234b069247304735abb1cfb9c8165c8d5e69aefc6b9'; expected='sha256:5e20a968d810da16801748eeacb9581a1b66e4c8c0a528bb00d66db0f55e53d8' ;;
        aarch64|arm64) arch=arm64; hash='6318301332d603e5be6c86873d879e3a710a8dba2e089a3907f58d3744d6abdd'; expected='sha256:36c992b899169f8ac40730be964c9cfeecb0d942c3a7419e022cb3c260c60df0' ;;
        *) die '仅支持 x86_64 和 ARM64。' ;;
    esac
    setup_docker
    volume="$name-data"
    existing=$(engine ps -a --format '{{.Names}}')
    if grep -Fxq -- "$name" <<< "$existing"; then
        die "容器 $name 已存在，未更改其运行状态。"
    fi
    data=$(engine volume ls --format '{{.Name}}')
    if grep -Fxq -- "$volume" <<< "$data"; then
        die "数据卷 $volume 已存在，请先核对数据。"
    fi
    if command -v ss >/dev/null && [[ -n $(ss -H -ltn "sport = :$port") ]]; then
        die "端口 $port 已占用，请使用 --port 指定其他端口。"
    fi
    image="ovh-console-private:$release-$arch"
    if ! engine image inspect "$expected" >/dev/null 2>&1; then
        if engine image inspect "$image" >/dev/null 2>&1; then
            die '本地同名镜像与发布版本不同，未替换。'
        fi
        printf '正在下载并校验 OVH Console %s (%s)…\n' "$release" "$arch"
        download "image-$arch.tar.gz" "$hash"
        engine image load < "$tmp/image-$arch.tar.gz" >/dev/null
    fi
    [[ $(engine image inspect --format '{{.Id}} {{.Architecture}}' "$expected") == "$expected $arch" ]] ||
        die '镜像 ID 或架构不匹配。'
    id=$(engine run -d --pull=never --name "$name" --restart unless-stopped \
        --log-driver json-file --log-opt max-size=10m --log-opt max-file=3 \
        --mount "type=volume,src=$volume,dst=/data" \
        -p "$bind:$port:20000" "$expected") || die "容器创建失败，请检查 docker ps -a 和端口占用。"
    for (( i=0; i<45; i++ )); do
        if engine exec "$id" wget -qO- http://127.0.0.1:20000/api/health >/dev/null 2>&1; then
            printf '\n安装成功  http://%s:%s/\n账号  admin（首次打开网页设置并确认密码）\n数据卷  %s\n' "$bind" "$port" "$volume"
            if [[ $bind == 127.* ]]; then
                echo '当前仅限本机访问。远程访问请配置 HTTPS 反向代理，并限制首次设置来源。'
            fi
            echo '使用同一脚本加 --source 可下载对应源码和 AGPL-3.0 许可证。'
            return 0
        fi
        sleep 1
    done
    die "健康检查未通过，保留容器及数据。请执行 docker logs $name 检查。"
}
main "$@"
