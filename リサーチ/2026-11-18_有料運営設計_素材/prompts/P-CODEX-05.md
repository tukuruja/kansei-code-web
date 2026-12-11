【指示ID YOTEI-OPS-20261118 / X-05 / 実施順 6 受入の再点検 / 呼出スキル ai-coordinator 2026-10-13-v1】
あなたは Codex。X-04（不合格・修正 12 件）への対応を再点検する。製品コードは編集しない。日本語。先頭に判定（合格／条件付き／不合格）と、12 件それぞれの「対応済み／一部／未対応」を表で。
## 読むもの（/Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/ 配下）
- answers/CODEX_X-04_受入.md（自分の前回指摘）
- claude/ENTRY_LEDGER_prod_20261118.md（本数訂正・入口の限定を追記）
- claude/SCHEMA_SUMMARY_prod_20261118.md（policy 19 表に訂正）
- claude/XTENANT_STATIC_CHECK_20261118.md（r2: 補助関数 36 本の点検結果を追加）
- claude/rpc_helpers_prod_20261118.sql（#3〜#5 で「未提示」とした補助関数 36 本の本文。member_caller_role・master_is_admin・app_receipt_gate_base・app_receipt_gate・app_money_admin・schedule_legacy_repair_allowed・schedule_payload_error・schedule_apply_resources・app_report_payload_error・master_row/usage/write/out・app_link_worker・app_site_ok・app_juchu_error・schedule_json・app_report_json・site_pipeline_items・*_request_prior など）
- claude/rpc_defs_prod_20261118.sql（前回と同じ 88 本）
- claude/tests/xtenant-check.cjs（r2: 成功対照・JWT=A/p_tenant=A/対象ID=B・判定の区別・前後比較・fixture の表を修正）
- claude/docs/00・01・04・05・06（#9〜#12 を反映）
- ../2026-11-18_有料運営設計_最終報告.md §2-3（本数の訂正）
## 点検
1. 12 件の対応状況を 1 件ずつ判定。#3〜#5 は補助関数の本文を読んで「呼出本人・所属・status=active・対象行の tenant_id 照合」が確認できるかを関数ごとに○×で。pipeline_save の estimate_id の扱いは「未確認」のままでよいか。
2. 試験スクリプト r2 の判定基準に残る抜け（最大 5 件、箇条書き）。
3. 「実行試験なし」の状態で、実施順 6 の受入として到達できる最上位の判定は何か（例: 条件付き＝静的点検は合格、実行試験は Docker 復旧後に必須）。その条件を明記。
4. 直すべき点を最大 8 件（ファイル名:箇所 → 修正案）。
