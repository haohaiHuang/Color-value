#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."

fail() { printf '%s\n' "$1" >&2; exit 1; }

# 自签的代码签名身份。TCC 对 ad-hoc 签名按 cdhash 记权限，每次重编译都会变、
# 导致重新弹授权框；用固定证书后按证书记，重编译不再需要重新授权。
identity='ColorValue Dev'
keychain="$HOME/Library/Keychains/login.keychain-db"

if security find-identity -v -p codesigning | grep -q "$identity"; then
    printf '签名身份已存在：%s\n' "$identity"
    exit 0
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

openssl req -x509 -newkey rsa:2048 -sha256 -days 3650 -nodes \
    -keyout "$tmp/key.pem" -out "$tmp/cert.pem" \
    -subj "/CN=$identity" \
    -addext "basicConstraints=critical,CA:FALSE" \
    -addext "keyUsage=critical,digitalSignature" \
    -addext "extendedKeyUsage=critical,codeSigning" >/dev/null 2>&1 \
    || fail '生成自签证书失败'

security import "$tmp/key.pem" -k "$keychain" -T /usr/bin/codesign >/dev/null \
    || fail '导入私钥失败'
security import "$tmp/cert.pem" -k "$keychain" -T /usr/bin/codesign >/dev/null \
    || fail '导入证书失败'
# 自签证书默认不受信任，必须显式标为代码签名可信，否则 find-identity 报 NOT_TRUSTED。
security add-trusted-cert -r trustRoot -p codeSign -k "$keychain" "$tmp/cert.pem" >/dev/null \
    || fail '设置代码签名信任失败'

security find-identity -v -p codesigning | grep -q "$identity" || fail '签名身份未生效'

printf '已创建签名身份：%s\n' "$identity"
