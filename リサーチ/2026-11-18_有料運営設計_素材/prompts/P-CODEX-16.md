【指示ID YOTEI-OPS-20261118 / X-16 / 製品修正候補 #3 r2＋#3b（ロック待ち後の再認可・9 RPC）の検証 / 呼出スキル ai-coordinator 2026-10-13-v1】
あなたは Codex。X-15 の指摘（#3 の既存受付結果を返す経路、同型 8 本の個別評価、待機を必須条件にした失効競合試験）への対応を検証する。製品コードは編集しない。本番・手元 DB に接続しない。日本語。先頭に判定: ①候補 #3 r2＋#3b（9 本）の受入（合格／条件付き／不合格）と本番適用前の条件（最大 5 件・当日と手元を分けて）、②無料試用開始前の水準（X-15 で「主因は製品の安全上の不足」とした点が閉じたか）。
## 今回の変更点（手元のみ・11-20 16 時台）
- fix-candidates/03_recheck_after_lock_r2_9rpcs.sql: 本番本文（rpc_defs_prod_20261118.sql）から生成。1 トランザクション・9 関数の CREATE OR REPLACE。変更は鍵の後に 1〜3 行足すだけで応答・順番・鍵の順序は変えない: schedule_save/schedule_delete は「schedule_request_prior が記録済み結果を返す直前」と「schedule_lock の直後」に can_write_business 再判定／pipeline_save/pipeline_delete は会社の advisory lock の直後（記録済み結果の返却より前）／member_set_role・member_reactivate・invite_revoke は相手行の FOR UPDATE 直後に member_caller_role を取り直して owner/office を再判定／member_set_name は同じく会員であることを再判定／site_library_rpc は会社の advisory lock（813）の直後に役割の select・許可役割・site_library_can_read・会社 active を取り直し adm を再計算。手元適用後の md5: evidence_20261119/local_apply/08_9rpcs_md5_before/after.txt。
- tests/lockwait-check.cjs: 9 RPC（schedule_save は予定鍵と受付番号鍵の 2 経路）それぞれで、別接続が「その RPC が最初に待つ鍵」（schedule_lock の 2 引数 advisory、schedule_request の advisory、site_pipeline の advisory、tenant_memberships/invites の行 FOR UPDATE、資料庫の advisory 813）を保持→RPC 送信→pg_stat_activity で待ちを観測→待ち中に呼出者の所属を inactive→鍵を解放。正常対照（鍵なし・active）つき。所属と同期 rev の表は試験自身が変えるので比較から除外。
  - **pre（本番定義に戻して実行）out/lockwait-pre.json/.md: 10 ケースすべてで待ちを観測し、すべて通った**（schedule_save 2 経路・schedule_delete・pipeline_save/delete・site_library_rpc(prepare) は行が変わる、member_set_role/set_name/reactivate・invite_revoke は 200/ok）。
  - **post（候補適用）out/lockwait-post.json/.md: 10 ケースすべて forbidden（site_library_rpc は 403）・行不変、正常対照は全部成功**。
- 全体試験 r11 を候補適用状態で再実行 → 298 結果の判定は候補前と完全同一（out/xtenant-result-r11-post03b）。再送試験 r4 も合格。
- 候補 #1 の本番動作確認: 直前の行データは取得済み（prod_apply/03_*_before_userchk）。本人の操作待ち。
## 読むもの
answers/CODEX_X-15_受入第8回.md、fix-candidates/03_recheck_after_lock_r2_9rpcs.sql、claude/rpc_defs_prod_20261118.sql（9 関数の原本）、tests/lockwait-check.cjs、out/lockwait-pre/post、out/xtenant-result-r11-post03b.md、LOCK_RECHECK_SCAN_20261120.md。
## 点検
1. 9 関数の差分が「再認可の追加だけ」で、応答・順番・鍵順序・例外の型を変えていないか（1 関数ずつ）。schedule_request_prior の直前・直後、pipeline の記録済み結果返却前、member の FOR UPDATE 後、資料庫の adm 再計算 の位置は妥当か。再判定後にさらに待つ行ロック（schedules/site_pipeline/site_documents の FOR UPDATE）が残る点の扱い。
2. 競合試験の設計（鍵の選び方・待ちの観測・inactive のタイミング・比較範囲）と結果の読み方。pre で全経路が通ったことの影響評価。
3. 本番適用前の条件（当日／手元）と、適用時に採る証拠。
4. X-15 ①の「製品の安全上の不足」は閉じたか。無料試用開始前の水準についての判定。
