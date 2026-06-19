【指示ID YOTEI-OPS-20261118 / X-21 / 候補 #3 r7 の試験・証拠の補完（X-20 残り①②）の確認 / 呼出スキル ai-coordinator 2026-10-13-v1】
あなたは Codex。X-20（answers/CODEX_X-20_候補3r7検証.md、条件付き受入）の手元の残り①②への対応を検証する。製品コードは編集しない。本番・手元 DB に接続しない。日本語。先頭に判定: ①手元の条件（X-20 残り①②）は閉じたか（合格／条件付き／不合格） ②候補 r7 の受入判定は X-20 から変わるか ③本番適用へ進むための残り（当日の条件だけになったか）。
## 今回の変更（手元のみ・2026-12-05 22 時 JST）
- 残り①: tests/lockwait-check.cjs に新ケース「member_reactivate（同期 rev 待ち中に owner→office 降格・office 対象）」を追加（保持側＝schedule_sync_rev 行の FOR UPDATE、保持側の取引の中で呼出者を owner→office、確定で解放、正常対照あり）。pre（本番原本）で待ち後に 200/ok で通り行が変化、post（r7）で 403/forbidden・行不変（r7 の書込後 364 行の owner 限定で取り消し）。
- 残り②: lockwait の各ケースに比較ハッシュ本体 snap_before／snap_after、基準の取り方 snap_before_source、保持側の状態 holder_state（解放方法・保持側の中の呼出者の役割と状態・保持側が止めているセッション数）を保存。各 run の JSON に試験 SHA と 9 関数 md5（replay-check.cjs と xtenant-check.cjs にも追加。旧版は *.r7.bak.cjs／*.r11.bak.cjs）。既存 run に後付けはしていない（すべて新しい run）。
- r7 SQL の 13 行目の古い説明（応答・順番・鍵の順序は変えない）を訂正（sha 812adefb…→b89c37db…、関数本文は不変＝訂正版を当てた後の md5 が 08_9rpcs_md5_after_r7.txt と一致）。訂正前は fix-candidates/03_recheck_after_lock_r7_9rpcs.before-comment-fix.sql。
- 結果: pre-r7b 27 ケースすべて通った（待ち 25、名簿行 2 件は原本で待ちなし＝既知）／post-r7b 27 ケースすべて拒否・行不変・待ち観測・対照 3 成立／再送 15/15／全体 r11 は post03r7 と 298 判定が同一（bad 0・unverified 1 既存・対照 88/88）。
- 対応表: claude/evidence_20261119/local_apply/R7B_EVIDENCE_MAP_20261205.md（sha256 と各 run の試験 SHA・9 関数 md5）。
## 読むもの
answers/CODEX_X-20_候補3r7検証.md、claude/tests/lockwait-check.cjs（r7 との差分は lockwait-check.r7.bak.cjs と比較）、tests/out/lockwait-pre-r7b.json・post-r7b.json（.md も）、tests/out/replay-result-post03r7b.json、tests/out/xtenant-result-r11-post03r7b.json、R7B_EVIDENCE_MAP_20261205.md、claude/fix-candidates/03_recheck_after_lock_r7_9rpcs.sql（訂正版）と before-comment-fix.sql、001-台帳.md の 12-05 の行。
## 点検
1. 残り①②が閉じたか（1 件ずつ）。新ケースの設計（保持側の取引の中での降格・基準の取り方・確定で解放）と pre/post の読み方。保存した snap_before／snap_after から no_change を独立に再計算して一致するか。
2. 各 run の試験 SHA・9 関数 md5 と対応表の整合。r7 SQL の訂正が説明だけで関数本文を変えていないこと。
3. 本番適用前に残る条件（当日の条件だけか）と、適用当日に採る証拠の確認（X-20 の表のとおりでよいか）。
4. 無料試用開始前の水準の判定と残り（最大 5 件・各 1 行・「製品の安全」か「試験の形式」か「本番反映」か）。
