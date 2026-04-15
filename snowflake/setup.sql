-- =============================================================================
-- Snowflake MCP Server セットアップ SQL
-- 対象アカウント: <YOUR_ACCOUNT>
-- 実行ロール: ACCOUNTADMIN
-- =============================================================================

-- ① ウェアハウス作成
-- X-SMALL / Auto Suspend 60秒 で MCP 専用に最小コスト運用
CREATE WAREHOUSE IF NOT EXISTS MCP_WH
  WAREHOUSE_SIZE = 'X-SMALL'
  AUTO_SUSPEND = 60
  AUTO_RESUME = TRUE
  INITIALLY_SUSPENDED = TRUE
  COMMENT = 'Cursor MCP Server 専用ウェアハウス';

-- ② ロール作成
CREATE ROLE IF NOT EXISTS MCP_ROLE
  COMMENT = 'Cursor MCP Server 専用ロール — 対象スキーマ読み取り専用';

-- ③ ウェアハウス使用権をロールに付与
GRANT USAGE ON WAREHOUSE MCP_WH TO ROLE MCP_ROLE;

-- ④ サービスユーザー作成 (TYPE = SERVICE)
--    TYPE = SERVICE: MFA 不要、パスワード認証不可、キーペア認証専用
--    RSA_PUBLIC_KEY には generate_keypair.sh で生成した公開鍵を貼り付ける
CREATE USER IF NOT EXISTS MCP_USER
  TYPE = SERVICE
  RSA_PUBLIC_KEY = '<YOUR_RSA_PUBLIC_KEY>'
  DEFAULT_ROLE = MCP_ROLE
  DEFAULT_WAREHOUSE = MCP_WH
  DEFAULT_NAMESPACE = CITIBIKE.PUBLIC
  COMMENT = 'Cursor MCP Server 専用サービスユーザー (キーペア認証)';

-- ⑤ ロールをユーザーに付与
GRANT ROLE MCP_ROLE TO USER MCP_USER;

-- ⑥ データベース・スキーマの使用権付与
--    接続先 DB / スキーマ を変更する場合はここを修正
GRANT USAGE ON DATABASE CITIBIKE TO ROLE MCP_ROLE;
GRANT USAGE ON SCHEMA CITIBIKE.PUBLIC TO ROLE MCP_ROLE;

-- ⑦ テーブルへの SELECT 権限付与
--    既存テーブル全て
GRANT SELECT ON ALL TABLES IN SCHEMA CITIBIKE.PUBLIC TO ROLE MCP_ROLE;
--    将来追加されるテーブルにも自動付与
GRANT SELECT ON FUTURE TABLES IN SCHEMA CITIBIKE.PUBLIC TO ROLE MCP_ROLE;

-- =============================================================================
-- 確認クエリ
-- =============================================================================

-- ユーザー確認
DESCRIBE USER MCP_USER;

-- ロールの権限確認
SHOW GRANTS TO ROLE MCP_ROLE;

-- ユーザーのロール確認
SHOW GRANTS TO USER MCP_USER;
