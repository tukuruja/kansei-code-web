【指示ID YOTEI-OPS-20261118 / X-10 / 実施順 2・6 の実行受入 第 3 回 / 呼出スキル ai-coordinator 2026-10-13-v1】
あなたは Codex。X-09 の指摘（①r5 不合格・②候補 #1 条件付き・③候補 #2(A) 条件付き）への対応を再点検する。製品コードは編集しない。本番・手元 DB に接続しない。日本語。先頭に判定 3 つ（①全体試験 r6 ②候補 #1 ③候補 #2(A)）と、候補ごとの「本番適用前に残る条件」（最大 5 件・無ければ「なし」）。
## 今回の変更点（手元のみ・11-20 02〜03 時）
- 領収書試験 r3 tests/receipt-expire-check.cjs: X-09 ②条件 3〜5 → read_only の比較を修正（呼出前後の R・B・A 全体と requests、変化が期限切れ行 1 件だけか・未期限行維持）、not_after・session 削除にも B 不変・requests 不変・未期限行維持を assert、ケース 1 に A 側不変、snapshot 本体・script と SQL の sha256 を JSON に同梱。結果 out/receipt-pre.json/.md（本番定義に戻して実行・ケース 1 の 4 RPC だけ不合格＝越境書込）、out/receipt-post.json/.md（9 ケース合格）。ログ -r3.log。
- 直接書込試験 r2 tests/direct-write-check.cjs: X-09 ③条件 2・3 → 表ごとの有効 payload（NOT NULL 列を型から生成）で POST/PATCH の列不一致を解消（未到達 0）、完全応答・行全体の前後・A の実在行（9 表）を保存、未到達があれば終了コード 2。**同一の本番相当 ACL で (A) 前→(A) 後の順に取得**: out/direct-prodlike-beforeA.json/.md（32 書込が RLS 到達 0 行・6 件 権限拒否）、out/direct-prodlike-afterA.json/.md（38 書込すべて 403/42501・行変化 0）。fixture_errors に作れなかった A 行の表（9 表・制約）。
- 全体試験 r6 tests/xtenant-check.cjs: X-09 ①の 8 件 → 対照にも LEAK/5xx 判定／generic 引数を関数名で fixture に対応付け（receipt・invite・pipeline・estimate・trade・joinreq・member）／破壊的 RPC は専用 fixture（site2・receipt2/3）／n/a を「引数上対象外」「fixture 不足」に区別／idB の成功は RPC 別期待値（ok-expected）に限定／tenant_id なし 14 表の前後 md5／receipt_list の日付。結果 out/xtenant-result-r6.json/.md: 294 結果・LEAK/CHANGED/ERROR 0・必須対照 39 本成功・成功 62・未検証 56（generic 46 本）。
- ハッシュ: tests/out/HASHES_20261120.txt（3 スクリプト＋候補 SQL 2 本）。本番適用案の下書き claude/docs/10_本番適用案_候補1_2A.md（承認前・未実施）。
## 読むもの
answers/CODEX_X-09_再受入.md、上記ファイル、claude/evidence_20261119/local_apply/03_*（本番相当 ACL の前後）、claude/fix-candidates/01・02、claude/docs/10。
## 点検
1. r6: X-09 の 8 件がどこまで埋まったか（1 件ずつ）。残る不足を優先順に最大 6 件。「実施順 2 の実行試験」として、無料試用の開始前（社外 5 社・無料・【試験】相当のデータ）に必要な水準に達しているか、それとも有料化前の水準か。
2. 候補 #1: X-09 ②の条件 3〜5 が満たされたか。本番適用前に残る条件（最大 5 件・無ければ「なし」）。docs/10 §1 の手順・証拠・戻し方の不足。
3. 候補 #2(A): X-09 ③の条件 1〜5 が満たされたか（列 ACL・継承・policy は本番読み取り q7/q13 で代替できるか）。本番適用前に残る条件（最大 5 件・無ければ「なし」）。docs/10 §2 の不足。
