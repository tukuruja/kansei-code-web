【指示ID YOTEI-OPS-20261118 / X-06 / 実施順 6 受入の第 3 回（静的点検のみの到達判定） / 呼出スキル ai-coordinator 2026-10-13-v1】
あなたは Codex。X-05（不合格・対応済み 2・一部 10）への追加対応を点検する。製品コードは編集しない。本番・手元の DB にも接続しない（読むのは下のファイルだけ）。日本語。先頭に判定（合格／条件付き／不合格）と、X-05 の 12 件それぞれの「対応済み／一部／未対応」を表で。
前提: Docker Desktop は本人の操作待ちで未復旧。実行試験（tests/xtenant-check.cjs）は今回も未実施。したがって今回求めるのは「実行試験なしで到達できる最上位＝条件付き（静的点検は合格・実行受入は保留）」に達したかの判定。達していなければ、達するための不足を最大 8 件で。
## 読むもの（/Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/ 配下）
- answers/CODEX_X-05_受入r2.md（自分の前回指摘。#1〜#12、スクリプト判定の抜け 5 件）
- claude/EVIDENCE_X05_20261119.md（新規。#1 の RLS フラグ・schema 権限・default ACL・表権限・関数 EXECUTE・policy・トリガ登録先・Realtime・拡張、#3 の一意制約・複合 FK・estimate_id の用途。生データは claude/evidence_20261119/q1〜q10 の .sql と .json）
- claude/RPC_DEPENDENCY_88_20261119.md と claude/rpc_dependency_88_20261118.tsv（新規。#2 の 88 入口→末端の依存表。認可・対象照合・JSON 生成・ロック・認可前書込の列）
- claude/XTENANT_STATIC_CHECK_20261118.md（r3〜r5 追記。r3 で追補 25 関数、r5 で #1・#3 の訂正）
- claude/rpc_helpers_prod_20261118.sql（末尾に追補 25 関数: schedule_resource_value_error・master_payload_error・app_report_doc_error・schedule_notes_json・schedule_request_reproject・site_pipeline_row_json・app_report_strip_money・app_cost_sheet_json・app_estimate_json・app_ledger_*_json・app_receipt_expire・app_receipt_expire_one・app_receipt_lock_ctx・session_alive）
- claude/rpc_defs_prod_20261118.sql（88 本。1467・1474・2827 の照合に使う）
- claude/tests/xtenant-check.cjs（r3: X-05 の判定抜け 5 件を反映。主要 RPC の有効 payload と成功期待値、必須対照不成立・入力不正・未検証・漏えい・B の行変化を非 0 終了に）
- claude/ENTRY_LEDGER_prod_20261118.md、claude/docs/00〜08
## 点検
1. 12 件を 1 件ずつ判定。#1〜#3 は EVIDENCE_X05 と依存表の内容で証拠が揃ったか。#4・#5 は追補 25 関数の本文で「対象行の tenant_id 照合」「認可前の UPDATE が自社行に限られること」が読めるか。
2. EVIDENCE_X05 の訂正「旧世代 19 表に authenticated の INSERT／UPDATE／DELETE 権限が残り、policy 0 本＋RLS 有効で拒否されている」の評価。この状態を「書込は RPC だけ」と書いてよいか、文書での正しい言い方と、REVOKE を強化候補にする優先度。
3. pipeline_save.estimate_id を「DB 参照しない外部ラベル」で確定してよいか（根拠: 列 text・FK なし・サーバ側で読み出す箇所なし・クライアントは自社データ内の find）。
4. 試験スクリプト r3 に残る判定基準の抜け（最大 5 件）。実行は不要、本文を読んで。
5. 判定: 「条件付き（静的点検は合格・実行受入は Docker 復旧後に必須）」に達したか。達していれば、実行試験で確かめるべき事項の一覧（最大 10 件）。達していなければ不足を最大 8 件（ファイル名:箇所 → 修正案）。
