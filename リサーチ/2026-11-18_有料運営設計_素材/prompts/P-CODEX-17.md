【指示ID YOTEI-OPS-20261118 / X-17 / 製品修正候補 #3 r3＋#3b（9 RPC）の再検証 / 呼出スキル ai-coordinator 2026-10-13-v1】
あなたは Codex。X-16 の不合格理由（資料庫の仕様変更・再認可後の行ロック待ち・競合試験の不足）への対応を検証する。製品コードは編集しない。本番・手元 DB に接続しない。日本語。先頭に判定: ①候補 r3（fix-candidates/03_recheck_after_lock_r3_9rpcs.sql）の受入（合格／条件付き／不合格）と本番適用前の条件（最大 5 件・当日／手元）、②X-15 ①の「製品の安全上の不足」が閉じたか、無料試用開始前の水準の判定。
## 今回の変更点（手元のみ）
- 候補 r3: X-16 (1) 資料庫の会社 active 条件を原仕様どおり context/list/authorize_download 以外にだけ（read_only 会社のダウンロードは従来どおり）／(2) 再認可の後にさらに待つ行ロックの直後にも同じ再認可を置いた（schedule_save/delete: schedules の FOR UPDATE 後、pipeline_save/delete: site_pipeline の FOR UPDATE 後、site_library_rpc: 文書行の FOR UPDATE 後とファイル行の FOR UPDATE 後 2 箇所）。member_reactivate の workers 更新は所属行の更新後で競合する鍵が無いので対象外。手元適用後の md5 evidence_20261119/local_apply/08_9rpcs_md5_after_r3.txt、原本 md5 08_9rpcs_md5_prod_original.txt（手元を本番原本に戻して採取）。
- 競合試験 r2 tests/lockwait-check.cjs: 待ちの観測を「対象 RPC の backend（PostgREST の pgrst_source 文）が保持側の pid に pg_blocking_pids でブロックされている」ことに変更し、**鍵保持・待ち観測・待ち後の拒否・行不変・正常対照 の全部を合否必須**に／所属表は呼出者本人の行だけ除外（相手の行の変化は検出）、同期 rev も比較／役割変更は値が変わる入力（worker→admin）、正常対照は別の値／追加ケース: schedule_save と pipeline_save の「記録済み結果の再送」（先に成功した受付番号で、受付番号鍵（または会社鍵）を保持→同じ受付番号で再送→待ち中に inactive→解放）、member_set_role の「降格」（待ち中に呼出者を owner→worker）／run に 9 関数の md5 と script sha256 を同梱。
  - **pre（本番原本）out/lockwait-pre.json/.md: 13 ケースすべて「待ちを観測」のうえ通った**（記録済み結果の再送 2 件は結果を返す・行不変、降格は役割変更が通る、他は行が変わる）。
  - **post（r3）out/lockwait-post.json/.md: 13 ケースすべて forbidden/403・行不変・正常対照成功・待ちを観測**。
- 再送試験 r4（r3 適用状態）out/replay-result-post03r3: 12 ケース合格。全体試験 r11 を r3 適用状態で再実行 → 298 結果の判定は候補前と同一（out/xtenant-result-r11-post03r3）。
- ハッシュ out/HASHES_20261120.txt（lockwait-check.cjs・候補 r3 を含む）。
## 読むもの
answers/CODEX_X-16_候補3検証.md、fix-candidates/03_recheck_after_lock_r3_9rpcs.sql、claude/rpc_defs_prod_20261118.sql（9 関数の原本）、tests/lockwait-check.cjs、out/lockwait-pre/post、out/replay-result-post03r3.md、out/xtenant-result-r11-post03r3.md。
## 点検
1. 9 関数の差分が「再認可の追加だけ」で、応答・順番・鍵順序・例外の型・原仕様の条件（資料庫の read_only 可）を変えていないか（1 関数ずつ）。再認可の位置（鍵の後と行ロックの後）は十分か。残る待ち箇所があれば具体に。
2. 競合試験 r2 の設計と結果の読み方。pre 13 件が通ったことの影響評価（記録済み結果の返却・降格を含む）。
3. 本番適用前の条件（当日／手元）と、適用時に採る証拠。
4. X-15 ①の「製品の安全上の不足」は閉じたか。無料試用開始前の水準の判定（残りがあれば最大 5 件・各 1 行・「製品の安全」か「試験の形式」かを明記）。
