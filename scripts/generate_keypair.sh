#!/bin/bash
# =============================================================================
# RSA キーペア生成スクリプト
# Snowflake MCP_USER (TYPE = SERVICE) のキーペア認証に使用
# =============================================================================

set -e

KEY_DIR="${HOME}/.snowflake"
PRIVATE_KEY="${KEY_DIR}/mcp_user_rsa_key.p8"
PUBLIC_KEY="${KEY_DIR}/mcp_user_rsa_key.pub"

echo "=== Snowflake MCP_USER RSA キーペア生成 ==="

# キーディレクトリ作成
mkdir -p "${KEY_DIR}"

# 秘密鍵生成 (PKCS#8 形式、パスフレーズなし)
openssl genrsa 2048 2>/dev/null | openssl pkcs8 -topk8 -nocrypt -out "${PRIVATE_KEY}"

# 公開鍵生成
openssl rsa -in "${PRIVATE_KEY}" -pubout -out "${PUBLIC_KEY}" 2>/dev/null

# 秘密鍵のパーミッションを制限
chmod 600 "${PRIVATE_KEY}"

echo ""
echo "生成完了:"
echo "  秘密鍵: ${PRIVATE_KEY}"
echo "  公開鍵: ${PUBLIC_KEY}"
echo ""
echo "=== Snowflake に登録する公開鍵 (ヘッダー/フッター除去済み) ==="
echo ""
grep -v "BEGIN\|END" "${PUBLIC_KEY}" | tr -d '\n'
echo ""
echo ""
echo "上記の文字列を setup.sql の <YOUR_RSA_PUBLIC_KEY> に貼り付けてください。"
