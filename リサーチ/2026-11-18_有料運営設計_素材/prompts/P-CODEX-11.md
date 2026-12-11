【指示ID YOTEI-OPS-20261118 / X-11 / 実施順 2・6 の実行受入 第 4 回 / 呼出スキル ai-coordinator 2026-10-13-v1】
あなたは Codex。X-10 の指摘への対応を再点検する。製品コードは編集しない。本番・手元 DB に接続しない。日本語。先頭に判定 3 つ（①全体試験 r7 ②候補 #1 ③候補 #2(A)）と、候補ごとの「本番適用前に残る条件」（最大 5 件・無ければ「なし」）。さらに「①が無料試用（社外 5 社・無料・【試験】相当）の開始前に必要な水準に達するまでに残る作業」を優先順に最大 6 件、各 1 行で（本人が続けるか判断する材料）。
## 今回の変更点（手元のみ・11-20 03 時台）
- 全体試験 r7 tests/xtenant-check.cjs: X-10 ①の重大指摘を修正 → tenant_id なし表の md5 を呼出し**前**に取得して比較（対照も）／idB でも A を比較（記録用の request 表は除く）／各呼出しの前後 snapshot（表ごとの md5・A/B/global）を full[].snap に保存／「参照 1 項目だけ B」の mix 4 件（日報の site だけ B・schedule だけ B、予定の worker だけ B、取込の worker だけ B・新しい source）／join_code_check・join_request_create が書く app_join_attempts は「呼出者本人の試行記録（user_id=auth.uid()）」なので期待どおりとして除外し、B の試行記録が増えたら CHANGED として検出・各呼出しの増分を full[].join_attempts_added に記録。結果 out/xtenant-result-r7.json/.md。
- 直接書込試験 r3 tests/direct-write-check.cjs: bigint の id に UUID を入れていた型不正を修正、型エラー（22*/23*/42P*）も未到達に数えて終了コード 2、各操作直後の行全体を calls[*].rows_after_op に保存。同一の本番相当 ACL で (A) 前→後: out/direct-prodlike-beforeA/afterA.json/.md。
- 領収書試験は r3 のまま（X-10 で条件 3 は実結果限定で充足）。
- docs/10 を X-10 のとおり訂正（トランザクション・「一覧表示でも更新が起きる」・依存関数と auth.uid/jwt・proconfig の採取・中止基準・復旧元 DDL の固定・列 ACL/継承/policy の採取・復旧 SQL の事前生成・具体的な動作確認）。
- ハッシュ tests/out/HASHES_20261120.txt（更新）。
## 読むもの
answers/CODEX_X-10_受入第3回.md、上記、claude/evidence_20261119/local_apply/03_*、claude/fix-candidates/01・02、claude/docs/10、claude/evidence_20261119/q7_policies.json・q13_x07.json。
## 点検
1. r7: X-10 の 6 件の到達点（1 件ずつ）。集計の正しい読み方（結果数・実送信数・必須対照・未検証の内訳）。残る作業を優先順に最大 6 件（上の「本人向け」）。
2. 候補 #1: X-10 の残り 4 条件のうち docs/10 の訂正で埋まったものと、本番適用の当日に採る証拠で埋まるもの、まだ手元で要るものを分ける。本番適用前に残る条件（最大 5 件・無ければ「なし」）。
3. 候補 #2(A): X-10 の残り 5 条件を同様に分ける。本番適用前に残る条件（最大 5 件・無ければ「なし」）。
