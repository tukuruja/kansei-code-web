【指示ID YOTEI-OPS-20261118 / X-14 / 実施順 2・6 の実行受入 第 7 回 / 呼出スキル ai-coordinator 2026-10-13-v1】
あなたは Codex。X-13 の指摘への対応を再点検する。製品コードは編集しない。本番・手元 DB に接続しない。日本語。先頭に判定 3 つ（①全体試験 r10＋役割 r3＋再送 ②候補 #1 ③候補 #2(A)）、候補ごとの「本番適用前に残る条件」（最大 5 件・無ければ「なし」。**当日に行うもの**と**手元で要るもの**を分けて）、①が無料試用開始前の水準に達したかの明言と残り（最大 5 件・各 1 行）。
## 今回の変更点（手元のみ・11-20 06 時台）
- 全体試験 r10 tests/xtenant-check.cjs（X-13 ①-1・2）: 試行記録 app_join_attempts は**全列**で行比較（既存行の変更・削除・他人の追加・他 RPC での追加はすべて CHANGED）／判定順を修正: LEAK・試行記録の CHANGED・global の CHANGED は by-design で上書きしない／join_request_create の許容は「呼出し前に保存した B の申請・開示の全行が不変、かつ本人の pending 申請 1 行と本人の開示 1 行だけが追加」の**行単位**／join_request_mine の対照は B 情報が tenant_id と会社名だけの時だけ by-design、それ以外は LEAK-in-control／直接 SELECT 22 件にも A/B の前後 snapshot／join_request_create の正常対照は「対照の直前に本人の会社の有効コードを作る」（tenantB/idB は B の既存コードを使い、snapshot 後に B の表を変えない）→ 対照 86/88（残 schedule_legacy_repair＝移行専用）／run に権限・RLS の証拠（relacl md5・列 ACL md5・policy 本文 md5・RLS 無効/強制の表・ロールの継承/bypassrls・script sha256）を summary.acl_evidence として同梱。**結果 out/xtenant-result-r10.json/.md: 298 結果・LEAK/CHANGED/ERROR 0・deny-expected 37・by-design 5・未検証 2（join_request_cancel tenantB の not_found、schedule_legacy_repair）**。
- 領収書 r5 tests/receipt-expire-check.cjs（X-13 ②-1）: 全 9 ケースで比較した全会社（A/B/R）の前後 snapshot 本体を保存。修正前: ケース 1 の 4 RPC のみ不合格、修正後: 9 ケース合格。out/receipt-pre/post.json。
- docs/10（X-13 ②-2・③-2・③-3）: §1 の中止基準を「適用前＝2 関数が修正前 md5・18 依存が post と一致／適用後＝2 関数が修正後 md5・18 依存不変」に訂正、行証拠の範囲（pending 全行＋直近 1 日の更新行）で他行不変を確認できる理由、§2-4b Storage 経路の依存根拠（bucket 非公開・policy 0・service_role 経由）、§2-5 復旧 SQL の生成器は grantor≠postgres で中止・手元検証の証拠の場所。
- 復旧の検証証拠（X-13 ③-3）: evidence_20261119/local_apply/06_restore_check/（(A) 前の relacl・(A) 後・生成した復旧 SQL・復旧後・diff＝同一・RESULT.txt）。tests/gen-restore-sql.cjs は grantor が postgres 以外なら中止。
- 直接書込 r5 tests/direct-write-check.cjs（X-13 ③-1）: run に acl_evidence（relacl/列 ACL/policy の md5・RLS・実効権限の件数）と script sha256 を同梱。out/direct-prodlike-beforeA/afterA（同一 ACL・前→後）。
- ハッシュ out/HASHES_20261120.txt。
## 読むもの
answers/CODEX_X-13_受入第6回.md、上記、claude/docs/10、claude/evidence_20261119/local_apply/06_restore_check/。
## 点検
1. X-13 の残り（①の 5・②の 3・③の 3）の到達点を 1 件ずつ。by-design の限定と判定順は受入できるか。無料試用開始前の水準に達したか／残り（最大 5 件・各 1 行）。
2. 候補 #1・#2(A): 本番適用前に残る条件を「当日」と「手元」に分けて（最大 5 件・無ければ「なし」）。
