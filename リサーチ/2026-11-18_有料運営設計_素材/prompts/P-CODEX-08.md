【指示ID YOTEI-OPS-20261118 / X-08 / 実施順 2・6 の実行受入（手元の試験環境） / 呼出スキル ai-coordinator 2026-10-13-v1】
あなたは Codex。Docker が復旧し、手元の試験環境（supabase local・本番の 67 表を全部含む dev-schema、追加 18 表あり）で実行試験を行った。その結果と、修正候補 #1（手元適用済み）・#2(A)（手元適用済み）を受け入れ判定する。製品コードは編集しない。本番・手元 DB にも接続しない（読むのは下のファイルだけ）。日本語。先頭に判定（合格／条件付き／不合格）を 3 つ: ①会社間分離の実行試験 r4 ②修正候補 #1 ③修正候補 #2(A)。本番適用の可否は別途本人が決めるので、「本番適用の前に満たすべき条件」を候補ごとに最大 5 件で。
## 読むもの（/Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/ 配下）
- answers/CODEX_X-06_受入r3.md・answers/CODEX_X-07_修正候補検証.md（自分の前回指摘。X-06 の試験スクリプト判定抜け 5 件、X-07 §5 の試験ケース）
- claude/tests/xtenant-check.cjs（r4: 実行版。slug・author_user_id・psql 直接・1 クエリ snapshot・60 秒制限・owner の login_codes 検証済み行・会社共有同意・領収書同意・保存系 6 本の有効 payload・idB で B の ID を使わない呼出しは対象外 n/a・idB 成功で漏えいも変化も無いものは ok-noleak-nochange）
- claude/tests/out/xtenant-result-r4-prefix.json/.md（修正前）・xtenant-result-r4-postfix.json/.md（#1 適用後）・xtenant-result-r4-post02A.json/.md（#2(A) 適用後）。json の full[] に全呼出しの body と応答。
- claude/tests/receipt-expire-check.cjs と out/receipt-pre.json/.md・receipt-post.json/.md（X-07 §5 #1 のケース 1・2・3・5。**修正前: ケース 1 で B の期限切れ行が failed に変わった（越境書込を実行で確認）。修正後: pending のまま、正常対照 ok**）
- claude/fix-candidates/01_receipt_expire_guard.sql（r2・X-07 の訂正反映）・02_revoke_legacy_tables.sql（r2・(A)(B) 分離）
- claude/evidence_20261119/local_apply/（01_before/after.txt＝関数 md5・所有者、02_relacl_before/after.txt＝表 ACL、02_effective_before/after.txt＝anon/authenticated の実効権限の件数）
- claude/evidence_20261119/q13_x07.json（X-07 の未確認を本番読み取りで解消: 所有者 postgres・invoker 2 本の本文・deferrable 0・default ACL の作成者）
- claude/XTENANT_STATIC_CHECK_20261118.md（r6）・claude/RPC_DEPENDENCY_88_20261119.md（r2）
## 点検
1. r4 の結果の読み方が正しいか: LEAK/CHANGED/ERROR 0・必須対照 19 本成功・拒否 55・n/a 52・ok-noleak 4・未検証 77（generic 入力 69 本）。「n/a（B の ID を使わない idB）」と「ok-noleak-nochange」の扱いは妥当か。ok-noleak 4 件（receipt_list 空一覧・receipt_ocr_gate schedule_not_found・report_unapprove not_approved・report_unlink_receipt already）は無害と言えるか。
2. 未検証 77 の内訳（generic 入力で forbidden になった RPC）は「認可で止まった」証拠になるか、「入力が不正で止まった」だけか。実行受入として追加すべき RPC 別ケースを優先順に最大 10 件。
3. X-06 の判定抜け 5 件（RPC 別の引数・session_verified・idB 期待値・SELF_ONLY・前後比較）が r4 でどこまで埋まったか。
4. 修正候補 #1: 実行結果（pre→post）で X-06 の越境更新が閉じたと言えるか。退行なし（全体試験の判定が修正前後で同一）の確認は十分か。
5. 修正候補 #2(A): 実効権限の前後（authenticated の INSERT/UPDATE/DELETE/TRUNCATE/REFERENCES/TRIGGER が 0 に、SELECT 17 は維持）と全体試験の同一性で、退行なしと言えるか。PostgREST 直接 PATCH/DELETE の結果（results の kind != rpc）はどう変わったか。
6. 残る不足と、本番適用前の条件（候補ごとに最大 5 件）。本番 DB と手元 dev-schema の差（追加 18 表）が判定に影響するか。
