【指示ID YOTEI-OPS-20261118 / X-09 / 実施順 2・6 の実行受入 第 2 回 / 呼出スキル ai-coordinator 2026-10-13-v1】
あなたは Codex。X-08 の指摘（①全体試験 不合格・②候補 #1 条件付き・③候補 #2(A) 条件付き）への対応を再点検する。製品コードは編集しない。本番・手元 DB にも接続しない（読むのは下のファイルだけ）。日本語。先頭に判定を 3 つ（①全体試験 r5 ②候補 #1 ③候補 #2(A)）。本番適用の可否は本人が決めるので、候補ごとに「本番適用前に残る条件」を最大 5 件（無ければ「なし」）。
## 今回の変更点（11-20 01〜02 時・手元のみ）
- 手元 DB の表権限を本番（q3）と同じに揃えた: tests/local_prod_like_acl.sql（q3 から生成）。適用後の実効権限 evidence_20261119/local_apply/03_effective_prodlike_before_A.txt は本番 q3 と一致（authenticated INSERT/DELETE 18・UPDATE 17・SELECT 17・TRUNCATE/REFERENCES/TRIGGER 19・anon 0）。(A) 適用後 03_effective_prodlike_after_A.txt は SELECT 17 のみ。03_relacl_prodlike_after_A.txt に表 ACL。
- 直接書込試験 tests/direct-write-check.cjs（19 表 × A/B × POST/PATCH/DELETE/GET、完全 body・応答・code・前後行数）: out/direct-prodlike-beforeA.json/.md と out/direct-prodlike-afterA.json/.md。
- 領収書試験 r2 tests/receipt-expire-check.cjs（X-08 ②の 5 条件: A にも同意・reserve/再送/target/withdraw の正常対照・read_only 会社・not_after 超過・session 削除・RPC ごとの期限切れ行・receipts 全列＋requests 比較・関数 md5 同梱）: 修正前（本番定義に戻して実行）out/receipt-pre.json/.md と -r2.log、修正後 out/receipt-post.json/.md と -r2.log。
- 全体試験 r5 tests/xtenant-check.cjs（X-08 ①の指摘: fixture 追加・RPC 別ケース 12 本・B の ID 判定拡張・SELF_ONLY を共通判定へ・対照 body 1 回生成・対照前後の B と tenantB モードの A も比較・直接 PATCH/DELETE を full へ・成功/拒否の分類拡張）: out/xtenant-result-r5.json/.md。参考に r4 の 3 版（prefix/postfix/post02A）と r4-prodlike-postA も残してある。
- 候補 SQL: fix-candidates/01_receipt_expire_guard.sql（r2）・02_revoke_legacy_tables.sql（r2・(A)(B) 分離）。(B) は今回も受入対象外。
## 読むもの
answers/CODEX_X-08_実行受入.md、上記のファイル、claude/evidence_20261119/local_apply/NOTE_local_vs_prod_grants.md、claude/rpc_defs_prod_20261118.sql・rpc_helpers_prod_20261118.sql（必要箇所）。
## 点検
1. r5: LEAK/CHANGED/ERROR 0・必須対照 30 本成功・未検証 81（generic 57 本）の読み方。n/a 58（B の ID なし 52＋tenant 引数なし）と ok-noleak 4（member_unlink_worker・receipt_list・receipt_ocr_gate・report_unlink_receipt）の妥当性。X-08 の判定抜け 5 件と追加ケース 10 件がどこまで埋まったか。残る不足を優先順に最大 8 件。
2. 候補 #1: 修正前後の r2 結果（pre: ケース 1 の 4 RPC すべてで越境書込、post: 9 ケース合格）で X-08 ②の 5 条件が満たされたか。read_only・not_after 超過で自社の先行更新が残る点は「仕様として明記」で足りるか。
3. 候補 #2(A): 本番相当 ACL での前後（実効権限・直接書込 19 表 × A/B・全体試験の同一性）で X-08 ③の 5 条件が満たされたか。POST が 13 表で 400（PGRST204・列不一致）になり権限判定まで到達していない点の扱い。invites・tenant_memberships が本番どおり SELECT 権限なし（403）である点。
4. 本番適用前に残る条件（候補ごとに最大 5 件）と、適用時に採る証拠 SQL（各 5 行以内）。
