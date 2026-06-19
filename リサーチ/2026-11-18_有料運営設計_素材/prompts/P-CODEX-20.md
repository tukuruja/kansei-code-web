【指示ID YOTEI-OPS-20261118 / X-20 / 製品修正候補 #3 r7＋#3b（9 RPC）の再検証 / 呼出スキル ai-coordinator 2026-10-13-v1】
あなたは Codex。X-19 の 4 条件（手元 3＋当日 1）への対応を検証する。製品コードは編集しない。本番・手元 DB に接続しない。日本語。先頭に判定: ①候補 r7（claude/fix-candidates/03_recheck_after_lock_r7_9rpcs.sql）の受入（合格／条件付き／不合格）と本番適用前の条件 ②X-15 ①の「製品の安全上の不足」は閉じたか（無料試用開始前の水準の判定）。
## 今回の変更点（手元のみ・2026-12-05 21〜22 時 JST）
- 候補 r7 は 11-21 に作成済み（X-19 の 2 群を反映: (1) pipeline_save の現場名分岐で待ち後に 0 行でも無条件に再判定、現場なし・担当者ありの workers 外部キー待ち後の再判定、書込直後の RAISE 再判定 (2) member_set_role／member_reactivate／member_set_name の書込後の再判定を操作固有の条件（owner 限定・office 対象は owner だけ・他人の名前変更の条件）まで）。11-21 はディスク逼迫で未適用・未試験だった。本日、手元に適用（md5 は claude/evidence_20261119/local_apply/08_9rpcs_md5_after_r7.txt）。
- 競合試験 r7（tests/lockwait-check.cjs、r6 との差分 tests/out/lockwait-check_r6_to_r7.diff）: X-19 条件 3「試験の形式」への対応を含む。
  - 試験側の欠陥を修正: 失効・降格の UPDATE は tenant_memberships のトリガ（schedule_sync_touch→schedule_sync_bump）で schedule_sync_rev の同じ行を書くため、保持側が同じ行に鍵を持つケース（同期 rev 待ち中の降格 2 件・現場名変更＋inactive 1 件）は試験自身が止まっていた（11-21 の pre はここで停止）。→ 保持側の取引の中で失効・降格させる（revokeInHolder。X-19 の成立形「保持接続自身が降格して COMMIT」と同じ）、比較の基準 s0 は保持側の取引の中から取る（baselineInHolder＝確定直前の状態）、保持側で失効させるケースは確定で解放。
  - 「現場なし・担当者あり」ケースは担当者 workers 行の FOR UPDATE で owner_worker_id の外部キー確認（FOR KEY SHARE）を待たせる形に修正（r6 試験は受付記録の行に鍵をかけ、新しい受付は待たなかった＝待ち未観測）。
  - 作業中に一度、保持側を rollback で解放したまま降格を入れたため r7 でも通るように見えた（試験の誤り。保持側の stderr と競合直後の呼出者の行で特定し、確定で解放に修正）。調査用の LW_ONLY／LW_DEBUG は既定で無効。
  - pre（本番原本・fix-candidates/00_revert_9rpcs_prod_original.sql で戻し md5 9/9 一致）: tests/out/lockwait-pre-r7.json/.md **26 ケースすべて通った**（拒否 0）。待ち観測 24（member_reactivate の名簿行 2 件は原本が名簿行を取らず待ちなし＝X-19 で既知）。
  - post（r7）: tests/out/lockwait-post-r7.json/.md **26 ケースすべて拒否・行不変・保持 PID 待ちを観測**。正常対照 3（restore 200/ok・read_only download 200/ok・prepare 403/read_only）成立。
- 再送（r7 適用）tests/out/replay-result-post03r7.md: 合格。全体試験 r11 を r7 適用で単独実行 tests/out/xtenant-result-r11-post03r7.json: 298 判定が r6 の結果（post03r6）と 1 件残らず同一、bad 0・unverified 1（既存）・対照 88/88・必須 64/64・by-design 5 は従来どおり。
- 証拠対応表（版・結果・md5・sha256）: claude/evidence_20261119/local_apply/R7_EVIDENCE_MAP_20261205.md。
## 読むもの
answers/CODEX_X-19_候補3r6検証.md、claude/fix-candidates/03_recheck_after_lock_r7_9rpcs.sql（r6 との差分も）、claude/rpc_defs_prod_20261118.sql（9 関数の原本）、claude/tests/lockwait-check.cjs と tests/out/lockwait-check_r6_to_r7.diff、tests/out/lockwait-pre-r7・post-r7、tests/out/replay-result-post03r7.md、tests/out/xtenant-result-r11-post03r7.json、R7_EVIDENCE_MAP_20261205.md、001-台帳.md の 12-05 の行。
## 点検
1. X-19 の 4 条件の到達点（1 件ずつ）。r7 の 2 群が全経路で閉じたか（現場名分岐の 0 行・現場なし担当者あり・所属管理 3 関数の操作固有条件）。書込後 RAISE の応答型・部分書込の取消・新たなデッドロック循環の有無。9 関数の原仕様保持。
2. 競合試験 r7 の修正（revokeInHolder・baselineInHolder・確定で解放・担当者行の待ち）が試験として妥当か（基準の取り方で誤って合格にならないか、pre で全件が通ることの意味）。pre 26・post 26・対照 3 の読み方。
3. 本番適用前の条件（当日／手元）と、適用時に採る証拠（#1 の prod_apply と同じ型）。
4. X-15 ①の「製品の安全上の不足」は閉じたか。無料試用開始前の水準の判定と残り（最大 5 件・各 1 行・「製品の安全」か「試験の形式」か）。
