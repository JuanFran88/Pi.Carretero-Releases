#!/bin/bash
set -Eeuo pipefail
umask 077
export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C.UTF-8
main(){
    [[ $EUID != 0 ]] || { echo "Ejecuta con tu usuario habitual"; exit 1; }
    [[ $# == 0 || ( $# == 1 && $1 == --check ) ]] || { echo "Uso: install.sh [--check]"; exit 2; }
    case "$(uname -sm)" in
        "Linux aarch64"|"Linux arm64") arch=arm64; bh=79b4cdaa5a147b206936d0752d962840e6d7785147be5a9cb2320ce9e58fba1b; ph=82ee1991e703c3ac712ca144b583af24a2b7f897a788bf6031a799824f0237f2 ;;
        "Linux x86_64") arch=amd64; bh=55d49876fde831dc49692e7acd1cd769bf80c5483c50db089fd0f4cf7277f555; ph=28f25dda81c51b8631fef33c58824c6211fcbf32aee5ba6168187eceebf4f2f3 ;;
        *) echo "Se requiere Linux ARM64 o AMD64"; exit 1;;
    esac
    [[ $(getconf LONG_BIT) == 64 ]] || exit 1
    tmp=$(mktemp -d /var/tmp/pc-install.XXXXXXXX)
    trap 'rm -rf -- "$tmp"' EXIT
    cd "$tmp"
    pkg=pi-carretero-0.1.1-linux-$arch.tar.gz
    boot=pi-carretero-bootstrap-0.1.1-linux-$arch.tar.gz
    raw=https://raw.githubusercontent.com/JuanFran88/Pi.Carretero-Releases/main
    assets=https://github.com/JuanFran88/Pi.Carretero-Releases/releases/download/v0.1.1
    cat > public.pem <<'KEY'
-----BEGIN PUBLIC KEY-----
MCowBQYDK2VwAyEAn83QyN/Efxl2CqlQIBEHErzJcP8GU8XGxqvyve4fQnk=
-----END PUBLIC KEY-----
KEY
    fetch(){
        curl -q --fail --silent --show-error --location --proto '=https' --proto-redir '=https' --connect-timeout 15 --max-time 300 --retry 2 --max-filesize "$3" -o "$2" "$1"
    }
    fetch "$raw/latest.json" latest.json 1048576
    fetch "$raw/latest.json.sig" latest.json.sig 64
    openssl pkeyutl -verify -rawin -pubin -inkey public.pem -in latest.json -sigfile latest.json.sig
    fetch "$assets/$boot" "$boot" 33554432
    fetch "$assets/$pkg" "$pkg" 536870912
    printf '%s  %s\n' "$bh" "$boot" "$ph" "$pkg" | sha256sum -c -
    tar -xzf "$boot" --no-same-owner
    ./bootstrap/pi-carretero-bootstrap verify --manifest latest.json --signature latest.json.sig --public-key public.pem --package "$pkg" --version 0.1.1
    if [[ ${1:-} == --check ]]; then
        echo "OK: descarga y verificación correctas. Sin instalación."
        return 0
    fi
    sudo /bin/bash -c '
        set -Eeuo pipefail
        umask 077
        export PATH=/usr/sbin:/usr/bin:/sbin:/bin
        dest=$(mktemp -d /var/tmp/pc-root.XXXXXXXX)
        trap "rm -rf -- $dest" EXIT
        cd "$dest"
        for f in "$2" "$3" latest.json latest.json.sig public.pem; do
            install -m 600 -- "$1/$f" "$f"
        done
        printf "%s  %s\n" "$4" "$2" "$5" "$3" | sha256sum -c -
        tar --no-same-owner -xzf "$2"
        ./bootstrap/pi-carretero-bootstrap install --manifest "$dest/latest.json" --signature "$dest/latest.json.sig" --public-key "$dest/public.pem" --package "$dest/$3" --version 0.1.1 --user "$6"
    ' pc-install "$tmp" "$boot" "$pkg" "$bh" "$ph" "$(id -un)" </dev/tty
}
main "$@"
