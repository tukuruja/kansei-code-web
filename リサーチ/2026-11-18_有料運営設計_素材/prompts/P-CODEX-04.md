【指示ID YOTEI-OPS-20261118 / X-04 / 実施順 6 別担当受入 / 呼出スキル ai-coordinator 2026-10-13-v1】
あなたは Codex。実施順 1・2・5 の成果物を、作者（Claude Code）とは別の担当として受け入れ点検する。製品コードは編集しない。日本語。先頭に判定（合格／条件付き／不合格）を書く。
## 読むもの（/Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/ 配下）
- 実施順 1: ENTRY_LEDGER_prod_20261118.md と .tsv、rpc_auth_secdef_95.txt
- 実施順 2: XTENANT_STATIC_CHECK_20261118.md、rpc_defs_prod_20261118.sql（本番 RPC 88 本の本文・秘密なし）、tests/xtenant-check.cjs（未実行の試験スクリプト）
- 実施順 5: docs/00〜06 の 7 文書
- 背景: ../2026-11-18_有料運営設計_最終報告.md の §2-3・§3
## 点検
1. 入口台帳の抜け: public 以外の schema、view、Realtime、Storage、GraphQL、トリガ関数の扱いが台帳の結論と矛盾しないか。「書き込みは RPC だけ」の根拠（policy 19 本が全部 SELECT）が TSV で裏付くか。
2. 静的点検の妥当性: rpc_defs の 88 本を自分でも読み、(a) 補助関数のガードが「呼んだ本人の所属＋停止中会員の除外」をしているか（member_caller_role・master_is_admin・site_library_can_read・app_receipt_gate_base・can_view_* の本文が rpc_defs に無ければ「未提示」と書く）(b) p_tenant 以外の ID（schedule/report/worker/site/id）を受ける関数で、対象行の tenant_id を照合していない疑いがあるものを列挙 (c) 戻り JSON に他社情報が混ざり得る箇所。
3. 試験スクリプトの妥当性: xtenant-check.cjs の判定基準（4xx／空／false を拒否とみなす）に抜けがないか。200 で「result: ok」だが対象が別会社、のような取りこぼしを指摘。改善案をコードの差分ではなく箇条書きで。
4. 文書 7 本: 法令・一次資料の引用が最終報告と食い違っていないか、置き字以外に個人情報・鍵が無いか、本人確認待ち／弁護士確認要の区分が妥当か。
5. 判定と、受入前に直すべき点を最大 12 件（「ファイル名:箇所 → 修正案」）。
