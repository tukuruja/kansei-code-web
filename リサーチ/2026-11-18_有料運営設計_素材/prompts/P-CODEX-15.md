【指示ID YOTEI-OPS-20261118 / X-15 / 実施順 2・6 の実行受入 第 8 回（最後の一巡）＋新発見の検証 / 呼出スキル ai-coordinator 2026-10-13-v1】
あなたは Codex。X-14 の「無料試用開始前に残る作業 5 件」への対応と、新しく見つかった製品の抜け（修正候補 #3）を点検する。製品コードは編集しない。本番・手元 DB に接続しない。日本語。先頭に判定 4 つ（①全体試験 r11＋役割 r4＋再送 r4 ②候補 #1〔本番適用済み・当日証拠の点検〕 ③候補 #2(A) ④候補 #3）、①が無料試用開始前の水準に達したかの明言。達していなければ「残り」を優先順に最大 5 件（各 1 行）。本人は「この回で不合格なら、必要な水準を ChatGPT も交えて決める」と判断しているので、**残りが「試験の形式上の完成度」なのか「製品の安全上の不足」なのかを分けて**書く。
## 今回の変更点（手元のみ・11-20 午後）
1. 全体試験 r11 tests/xtenant-check.cjs（X-14 ①-1・2）: 参加コード系の応答を**許可項目に限定**（join_code_check: result/discloses/discloses_to/disclosure_version/tenant_name、join_request_create: result/request_id/tenant_name/already。本文に tenant_id が出ない事も条件）／join_request_create の許容に A 側不変を追加／対照でも試行記録を全列で行比較、join_request_mine の by-design は B/global/試行記録が不変の時だけ／直接 SELECT・PATCH・DELETE に A/B の差分判定（CHANGED-by-select / CHANGED-A）／移行 RPC は形式の正しい入力で認可を通過（not_found）／他社参照 3 件（estimate_list p_site=B→ok で空＝期待値に固定、receipt_list p_schedule=B→ok で空、trade_master_save 既存 B→not_found）。**結果 out/xtenant-result-r11.json/.md: 298 結果・LEAK/CHANGED/ERROR 0・deny-expected 39・by-design 5・未検証 1（join_request_cancel tenantB の not_found）・正常対照 87/88（残 1 は本人が会員でコードが already_member）**。
2. 役割横断 r4 tests/roles-check.cjs（X-14 ①-3）: 全会社に会社名入りの実データ（現場・予定・見積・原価表・名簿・パイプライン・工種・提出済み領収書・資料庫の文書＋ready の版）、応答に他社の会社名・ID が無いこと、許可時に自社データが返ること。**276 呼出すべて期待どおり・他社の目印の混入 0・拒否時の副作用 0**（allow_with_empty_data=9 は判定の目印の取り方の問題で、応答は自社データ入り）。
3. 再送 r4 tests/replay-check.cjs（X-14 ①-4）: 同一受付番号で inactive 後・suspended 後の再送（7・8）合格。**ケース 9「ロック待ち中に所属 inactive」: 別接続で予定の鍵（schedule_lock と同じ advisory lock）を保持→schedule_save がロック待ち（pg_stat_activity で待ちを確認）→待ち中に所属を inactive→鍵を解放 → 修正前: 200/saved で schedules・schedule_requests・schedule_sync_rev が変わった（期待は forbidden・行不変）**。out/replay-result.json（修正前の最終）。
4. **新発見 → 製品修正候補 #3** fix-candidates/03_recheck_after_lock_schedule_save.sql: schedule_save は can_write_business をロック前に 1 回しか判定しない（report_save・master_save・estimate_save・receipt_* は鍵の後に再判定）。候補は schedule_lock の直後に同じ判定を 1 行足すだけ。手元適用後: ケース 9 が forbidden・行不変（out/replay-result-post03）、全体試験 r11 の判定は不変（out/xtenant-result-r11-post03、実行中なら無視可）。静的走査 claude/LOCK_RECHECK_SCAN_20261120.md: ロック→書込のある 40 RPC のうち、鍵の後に認可関数が無い **9 本**（schedule_save・schedule_delete・pipeline_save・pipeline_delete・member_set_role・member_set_name・member_reactivate・invite_revoke・site_library_rpc）。残り 8 本は候補 #3b として未作成。**影響の評価（自社内・ロック待ちの数秒の窓・所属停止直後の利用者）と、無料試用前に直すべきかの判断を求める。**
5. 候補 #1 は **本番に適用済み**（本人承認・11-20 13:25 JST）。証拠 claude/evidence_20261119/prod_apply/: 00_precheck（20 関数が手元基準と一致: 2 関数＝修正前 md5・18 依存＝post）、01_before_ddl.sql（復旧元）、01_rows_before（app_receipts 0 行・requests 0 行）、02_applied.sql（begin〜commit）、02_funcs_after（20 関数が手元の修正後と一致）、02_rows_after（0 行・同一）。本人の動作確認（一覧を 1 回開く）は未。
6. 候補 #2(A) は未適用（X-14 の手元 3 件のうち docs の更新は済み、旧 run の権限状態の固定と Storage 本番版の対応は未）。
## 読むもの
answers/CODEX_X-14_受入第7回.md、上記ファイル、claude/docs/10、claude/evidence_20261119/prod_apply/。
## 点検
1. X-14 ①の 5 件の到達点（1 件ずつ）。無料試用開始前の水準に達したか。残りは「試験の形式」か「製品の安全」か。
2. 候補 #1 の本番適用の証拠は手順どおりか（不足があれば指摘）。
3. 候補 #2(A) の残り。
4. 候補 #3: 本文の確認、影響、同型 8 本の扱い、本番適用前の条件（最大 5 件）。
