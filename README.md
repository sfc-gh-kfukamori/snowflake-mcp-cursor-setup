# Cursor × Snowflake MCP Server セットアップガイド

Cursor IDE から **Model Context Protocol (MCP)** 経由で Snowflake に接続し、AI チャットから直接 SQL を実行できる環境を構築するガイドです。

## アーキテクチャ概要

```
Cursor IDE (Agent モード)
    │
    │  stdio (JSON-RPC)
    ▼
mcp-snowflake サーバー  ← uvx で自動起動 (ローカル)
    │
    │  Snowflake Connector (キーペア認証)
    ▼
Snowflake (MCP_USER / MCP_ROLE / MCP_WH)
    │
    └── CITIBIKE.PUBLIC (SELECT のみ)
```

### ポイント: なぜ Snowflake Managed MCP (/mcp/sse) ではないのか

Snowflake は `/mcp/sse` エンドポイントのマネージド MCP サーバーを提供していますが、
有効化にはアカウント側の設定が必要で、全アカウントで即時利用できるわけではありません。
本構成ではコミュニティ製 `mcp_snowflake` パッケージをローカルで起動する **stdio トランスポート**方式を採用します。
この方式の方が設定がシンプルで、認証情報の管理も明確です。

---

## 前提条件

| 項目 | 要件 |
|------|------|
| OS | macOS (Linux も基本同様) |
| Cursor | 最新版 |
| uv / uvx | `curl -LsSf https://astral.sh/uv/install.sh \| sh` |
| Snowflake ロール | `ACCOUNTADMIN`（セットアップ時のみ） |
| Python | 3.10 以上（uvx が自動管理） |

---

## セットアップ手順

### ステップ 1: RSA キーペアの生成

```bash
chmod +x scripts/generate_keypair.sh
./scripts/generate_keypair.sh
```

実行すると以下のファイルが生成されます：

| ファイル | 用途 |
|----------|------|
| `~/.snowflake/mcp_user_rsa_key.p8` | 秘密鍵（**絶対にコミット禁止**） |
| `~/.snowflake/mcp_user_rsa_key.pub` | 公開鍵（Snowflake に登録） |

スクリプト末尾に表示される公開鍵文字列（Base64）を控えておきます。

---

### ステップ 2: Snowflake オブジェクトの作成

`snowflake/setup.sql` を Snowsight または SnowSQL で実行します。

実行前に以下を書き換えてください：

```sql
-- setup.sql 内
RSA_PUBLIC_KEY = '<YOUR_RSA_PUBLIC_KEY>'  -- ステップ1 で生成した公開鍵に置き換え
```

#### 作成されるオブジェクト

| オブジェクト | 種別 | 説明 |
|-------------|------|------|
| `MCP_WH` | Warehouse | X-SMALL / Auto Suspend 60秒 |
| `MCP_ROLE` | Role | CITIBIKE.PUBLIC の SELECT のみ |
| `MCP_USER` | User (TYPE=SERVICE) | キーペア認証専用、MFA 免除 |

#### ポイント: TYPE = SERVICE の重要性

```sql
CREATE USER MCP_USER
  TYPE = SERVICE  -- ← これが重要
  ...
```

Snowflake でアカウントレベルの MFA ポリシーが有効な場合、通常ユーザーは
パスワード認証時に MFA が要求されます。`TYPE = SERVICE` を指定することで：

- MFA が免除される（サービスアカウント向け）
- パスワード認証が無効化される（キーペア認証のみ許可）
- 意図しないブラウザ認証を防止できる

---

### ステップ 3: Cursor の MCP 設定

`cursor/mcp.json.example` を `~/.cursor/mcp.json` にコピーして編集します。

```bash
cp cursor/mcp.json.example ~/.cursor/mcp.json
```

以下の箇所を実際の値に書き換えます：

```json
{
  "mcpServers": {
    "snowflake_citibike": {
      "command": "/Users/<YOUR_USERNAME>/.local/bin/uvx",
      "args": ["--from", "mcp_snowflake", "mcp-snowflake"],
      "env": {
        "SNOWFLAKE_AUTH_TYPE": "private_key",
        "SNOWFLAKE_ACCOUNT": "<YOUR_ACCOUNT>",
        "SNOWFLAKE_USER": "MCP_USER",
        "SNOWFLAKE_PRIVATE_KEY_PATH": "/Users/<YOUR_USERNAME>/.snowflake/mcp_user_rsa_key.p8",
        "SNOWFLAKE_WAREHOUSE": "MCP_WH",
        "SNOWFLAKE_ROLE": "MCP_ROLE",
        "SNOWFLAKE_DATABASE": "CITIBIKE",
        "SNOWFLAKE_SCHEMA": "PUBLIC"
      }
    }
  }
}
```

| プレースホルダー | 置き換える値 |
|-----------------|-------------|
| `<YOUR_USERNAME>` | macOS ユーザー名（`whoami` で確認） |
| `<YOUR_ACCOUNT>` | Snowflake アカウント識別子（例: `SFSEAPAC-K_FUKAMORI`） |

#### ポイント: `command` にフルパスが必要な理由

Cursor は起動時に独自の環境でプロセスを起動するため、ターミナルの `$PATH`
（`~/.local/bin` 等）を継承しません。`uvx` のパスを相対指定（`uvx`）にすると
「command not found」エラーになります。必ず `which uvx` で取得したフルパスを指定してください。

```bash
which uvx
# → /Users/<YOUR_USERNAME>/.local/bin/uvx
```

---

### ステップ 4: Cursor の再起動・確認

1. Cursor を完全に再起動（⌘Q → 再起動）
2. `Settings → MCP` を開く
3. `snowflake_citibike` が **緑 (enabled)** になっていることを確認

エラーの場合は「Reload」ボタンを押してログを確認してください。

---

## 動作確認

Cursor のチャット（Agent モード）で以下のように話しかけます：

```
CITIBIKE の TRIPS テーブルから先頭10件を見せて
```

```
CITIBIKE.PUBLIC にあるテーブルを全て教えて
```

```
SELECT COUNT(*) FROM CITIBIKE.PUBLIC.TRIPS を実行して
```

---

## 利用可能な MCP ツール

| ツール名 | 説明 |
|----------|------|
| `execute_query` | SELECT / SHOW / DESCRIBE / WITH を実行 |
| `list_databases` | アクセス可能な DB 一覧を取得 |
| `list_views` | 指定 DB/スキーマのビュー一覧を取得 |
| `describe_view` | ビューの定義・カラム情報を取得 |
| `query_view` | ビューからデータを取得（行数制限付き） |

> **注意**: `execute_query` は読み取り系 SQL のみ受け付けます（INSERT/UPDATE/DELETE は不可）。
> テーブルも MCP_ROLE が SELECT 権限を持つもののみアクセス可能です。

---

## アクセス制御の追加・変更

### 別テーブルを追加する場合

```sql
GRANT SELECT ON TABLE <DB>.<SCHEMA>.<TABLE_NAME> TO ROLE MCP_ROLE;
```

### 別スキーマ全体を追加する場合

```sql
GRANT USAGE ON DATABASE <DB> TO ROLE MCP_ROLE;
GRANT USAGE ON SCHEMA <DB>.<SCHEMA> TO ROLE MCP_ROLE;
GRANT SELECT ON ALL TABLES IN SCHEMA <DB>.<SCHEMA> TO ROLE MCP_ROLE;
GRANT SELECT ON FUTURE TABLES IN SCHEMA <DB>.<SCHEMA> TO ROLE MCP_ROLE;
```

### 書き込みを許可する場合

`mcp.json` の args に `--allow_write` は不要です（このパッケージは読み取り専用固定）。
書き込みが必要な場合は `mcp_server_snowflake` (0.3.8, CLI 引数版) に切り替え、
Snowflake 側でも INSERT/UPDATE/DELETE 権限を付与してください。

---

## セキュリティ上の注意

| 項目 | 対応 |
|------|------|
| 秘密鍵 (`*.p8`) | `.gitignore` で除外済み。リポジトリに絶対コミットしない |
| `~/.cursor/mcp.json` | `.gitignore` で除外済み。認証情報が含まれる |
| `mcp.json.example` | プレースホルダーのみ。実際の値は含まない |
| MCP_USER の権限 | SELECT のみ。最小権限原則に基づく |
| キーペアのローテーション | 定期的に `generate_keypair.sh` を再実行し `ALTER USER MCP_USER SET RSA_PUBLIC_KEY=...` で更新 |

---

## トラブルシューティング

### Cursor で MCP がエラーになる

1. **`uvx` のパス確認**: `which uvx` でフルパスを取得し `mcp.json` の `command` を更新
2. **キーファイルの存在確認**: `ls -la ~/.snowflake/mcp_user_rsa_key.p8`
3. **接続テスト**: ターミナルで手動テスト

```bash
SNOWFLAKE_AUTH_TYPE="private_key" \
SNOWFLAKE_ACCOUNT="<YOUR_ACCOUNT>" \
SNOWFLAKE_USER="MCP_USER" \
SNOWFLAKE_PRIVATE_KEY_PATH="$HOME/.snowflake/mcp_user_rsa_key.p8" \
SNOWFLAKE_WAREHOUSE="MCP_WH" \
SNOWFLAKE_ROLE="MCP_ROLE" \
SNOWFLAKE_DATABASE="CITIBIKE" \
SNOWFLAKE_SCHEMA="PUBLIC" \
/Users/<YOUR_USERNAME>/.local/bin/uvx --from mcp_snowflake mcp-snowflake
```

### MFA エラーが出る

MCP_USER が `TYPE = SERVICE` で作成されているか確認：

```sql
DESCRIBE USER MCP_USER;
-- TYPE の列が SERVICE になっていれば OK
```

`TYPE = PERSON` の場合はユーザーを作り直してください：

```sql
DROP USER MCP_USER;
-- setup.sql の CREATE USER 文を再実行
```

### 公開鍵の不一致エラー

```bash
# 公開鍵を再表示
grep -v "BEGIN\|END" ~/.snowflake/mcp_user_rsa_key.pub | tr -d '\n'

# Snowflake に再登録
ALTER USER MCP_USER SET RSA_PUBLIC_KEY='<上記の文字列>';
```

---

## ファイル構成

```
.
├── README.md                    # このファイル
├── .gitignore                   # 秘密鍵・認証情報を除外
├── cursor/
│   └── mcp.json.example         # Cursor MCP 設定テンプレート
├── scripts/
│   └── generate_keypair.sh      # RSA キーペア生成スクリプト
└── snowflake/
    └── setup.sql                # Snowflake オブジェクト作成 SQL
```

---

## 参考

- [mcp-snowflake (GitHub)](https://github.com/dynamike/mcp-server-snowflake)
- [Model Context Protocol 仕様](https://spec.modelcontextprotocol.io/)
- [Snowflake: サービスユーザーの作成](https://docs.snowflake.com/en/user-guide/admin-user-management#creating-a-service-user)
- [Snowflake: キーペア認証](https://docs.snowflake.com/en/user-guide/key-pair-auth)
- [uv / uvx のインストール](https://docs.astral.sh/uv/getting-started/installation/)
