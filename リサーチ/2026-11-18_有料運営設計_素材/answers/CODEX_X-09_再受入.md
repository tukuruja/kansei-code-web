① **不合格：全体試験 r5** — 改善は確認できますが、未検証と判定処理の不足が残ります。  
② **条件付き：候補 #1** — 4 RPCの越境UPDATE遮断を確認。r2の比較・assertに不足があります。  
③ **条件付き：候補 #2(A)** — 表レベルの権限取消を確認。直接書込試験と回帰証拠は未完です。

YOTEI-OPS-20261118／X-09。指定ファイルだけを読み、DB接続・試験再実行・製品コード編集は行っていません。本番適用の可否とは分けた受入判定です。

**1．全体試験 r5**

集計は保存JSONと整合します。ただし、各数字の意味を限定する必要があります。[r5集計](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/out/xtenant-result-r5.md:4>)

| 項目 | 正確な読み方 |
|---|---|
| LEAK／CHANGED／ERROR＝0 | 現在の判定処理による結果。後述の判定抜けが残る |
| 必須対照30本成功 | 充足。対照全体では88本中55本を成功認定、33本は成功未認定 |
| 未検証81件 | genericの結果66件＋専用caseの疑問符付き15件 |
| genericCases＝57 | generic入力を使うRPCの本数。81件とは単位が異なる |
| n/a＝58件 | B IDなし52件＋会社引数なし6件 |
| calls＝294 | 未送信のn/aを含む結果行数。保存された実送信は236件 |
| denyAuth＝78 | 疑問符付き15件を含む。「認可拒否78件確定」ではない |

未検証81件も、成功未認定の対照やfixture不足をすべて数えた「不足総数」ではありません。

X-08の判定抜け5件は、次の到達点です。

| 指摘 | 再判定 |
|---|---|
| RPC別引数・成功値 | **一部改善。** 専用caseは19→31本、必須対照は19→30本。generic57本と、正常対照が`intake_closed`の専用caseが残る |
| session_verified | 正常owner対照は成立。6役割・所属停止・会社状態・失効状態の横断試験は残る |
| idB期待値 | 会員ID検出と領収書・承認・リンクfixtureは改善。実在対象未使用のn/a、参照の複合置換、期待応答の未定義が残る |
| SELF_ONLY | **未解消。** 早期分岐は除去されたが、対照応答のLEAK・5xxを異常判定へ反映しない |
| 前後比較・保存 | bodyの1回生成、対照前後のB、tenantB時のA、直接PATCH／DELETE保存は改善。比較対象と証拠保存に不足が残る |

特に、対照では`classify(rc).leaks`を保存しても、verdictを`LEAK`や`ERROR`へ変更しません。異常集計はverdictの接頭辞だけを見るため、**SELF_ONLYを含む対照で漏えい・5xxを見逃す構造**が残っています。今回の保存結果では対照のleaksは空、5xxもありません。[対照判定処理](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/xtenant-check.cjs:145>)

**n/aとok-noleakの妥当性**

会社引数なし6件は対象外として妥当です。ただし、判定方法は関数引数ではなく生成bodyの一致です。会社引数のない`join_request_cancel`では、tenantB／idBで同じB申請を重複送信しています。

B IDなし52件には、正当な対象外とfixture不足が混在しています。少なくとも次の11本は、実在対象を使う試験が残ります。

`estimate_delete`、`invite_revoke`、`join_request_decide`、`master_delete`、`master_hide`、`master_usage_counts`、`pipeline_delete`、`receipt_cancel`、`receipt_commit`、`receipt_view_target`、`trade_master_hide`。

領収書3本は、作成済み`fx.receipt`があるのにgeneric引数生成で使用していません。[引数生成・fixture](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/xtenant-check.cjs:91>)

| ok-noleakの4件 | 評価 |
|---|---|
| `member_unlink_worker` | `unlinked:0`。今回のB不変は認める。ただしBの実workerリンクを準備していない |
| `receipt_list` | 空一覧にB情報はない。ただしfixtureは11月5日、検索は11月1日だけ。正常対照も空で、実在領収書の読取対照として不足 |
| `receipt_ocr_gate` | 実在B予定をA会社で指定して`schedule_not_found`。A正常対照も成立し、今回の期待値として妥当 |
| `report_unlink_receipt` | A/B実リンクを準備し、A正常解除も成立。B ID指定時の`already:true`とB不変は、今回の期待値として妥当 |

ただし、現在も「idBでCHECKなら一律ok」へ変換しています。4本それぞれの期待応答へ限定すべきです。[共通変換](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/xtenant-check.cjs:155>)

**X-08の追加ケース10件**

| ケース | 到達点 |
|---|---|
| `receipt_reserve` | 正常予約・B予定指定を追加。r2で正常再送も確認。各状態・再送分岐を網羅した試験には未達 |
| `receipt_upload_target` | 正常pendingと実在B ID拒否を確認。failed状態は残る |
| `receipt_withdraw` | 正常取消と実在B ID拒否を確認。既存requestの再送は残る |
| `site_library_confirm_upload` | **未達。** 正常対照が403／`intake_closed`。実document・file・有効trialがない |
| `site_library_rpc` | enabled状態の正常list、他社拒否を確認。実document／versionを使う経路は残る |
| `schedule_save_imported` | 正常保存、B siteで`invalid(reason:site)`を確認。workerだけBは残る |
| `member_set_role` | 有効役割・実在会員の正常対照とB ID拒否を確認 |
| `join_request_cancel` | A本人の実申請取消と、B本人の実pending申請拒否を確認 |
| `report_unapprove` | 承認済みfixture・正しい版で、正常取消とB不変を確認 |
| `report_unlink_receipt` | 実リンクの正常解除と、B ID指定時のB不変を確認 |

**残る不足：優先順8件**

1. 対照にもLEAK・5xx・変更の共通判定を適用し、終了判定へ反映する。
2. n/aを「引数上対象外」と「実在fixture不足」に分け、上記11本以上を補試験する。
3. `site_library_confirm_upload`の正常対照を成立させ、実document／fileを使う経路を確認する。
4. `tenant_id`なしの関係表も比較し、各呼出し前後のA/Bとsnapshot実値を保存する。idB時のA変更も確認する。
5. 参照を1項目ずつBへ変更する。特にimportのworkerだけB、日報のsite／schedule個別指定を追加する。
6. `receipt_list`の日付と実fixtureを一致させ、Bの実workerリンクを準備し、ok-noleakの期待値をRPC別に固定する。
7. generic57本と成功未認定の対照を正常payload・状態へ置き換え、認可拒否と入力不正を分ける。
8. 6役割・所属停止・会社状態・セッション失効・再送・ロック待ち中の失効を必要経路へ追加する。

**2．候補 #1**

**当該越境UPDATEの遮断は確認できました。** 修正前はケース1の4 RPCすべてで、`forbidden`応答にもかかわらずB期限切れ行が`failed`へ変化。修正後は4本ともBの領収書全列・requests比較が不変となり、保存判定は9ケース合格です。[修正前](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/out/receipt-pre.md:6>)・[修正後](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/out/receipt-post.md:6>)

ただし、**9ケース合格を、そのままX-08の5条件すべて充足とは扱えません。**

| X-08②の条件 | 再判定／本番適用前に残る条件 |
|---|---|
| 1．A同意済みでB領収書ID→not_found | **充足。** 両RPCで確認。残条件なし |
| 2．reserve・再送・target・withdraw正常対照 | **充足。** duplicate、取得先、取消後状態、request記録を確認。残条件なし |
| 3．read_only・not_after・session削除、残存仕様 | **一部。** read_onlyの誤比較を修正し、not_after・session削除を含む実前後差分と未期限行維持をassertする |
| 4．RPC別期限切れfixture、A/B全列＋requests比較 | **一部。** B比較は成立。各呼出しのA側も比較し、前後snapshot本体を保存する |
| 5．版・依存定義・復旧DDL／所有者／ACL | **一部。** script／SQLのhash、session系依存の定義・所有者・ACL、正確な復旧手順を対応付ける |

条件3の具体的な不足は次のとおりです。

- read_onlyの`b_unchanged`は`same(snap(B), snap(B))`で、**呼出後2回の比較**です。
- `only_own_rows_touched`は、最初から自社行だけに絞ったsnapshotを調べています。
- not_after超過では拒否理由だけをassertし、先行更新・他社不変・requests不変はassertしていません。[該当処理](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/receipt-expire-check.cjs:55>)

read_only・not_after超過の自社先行更新は、候補SQLに明記済みで実定義とも整合します。**越境更新を止める今回の範囲では、仕様として明記する扱いで足ります。ただし、誤った比較の補修は必要です。** 「拒否応答なら更新ゼロ」「失効後は一切書込不可」という保証にはなりません。

定義MD5は2 helperだけが変化し、保存された他7関数は不変でした。原本／候補SQLとpre／postのMD5対応も確認できました。一方、script hash、session系依存、所有者・ACLまで含む復旧証拠は残ります。

**3．候補 #2(A)**

表レベルの是正は確認できます。[適用前の実効権限](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/evidence_20261119/local_apply/03_effective_prodlike_before_A.txt:1>)・[適用後の実効権限](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/evidence_20261119/local_apply/03_effective_prodlike_after_A.txt:1>)

| authenticated | 前 | 後 |
|---|---:|---:|
| INSERT／DELETE | 各18表 | 各0 |
| UPDATE | 17表 | 0 |
| TRUNCATE／REFERENCES／TRIGGER | 各19表 | 各0 |
| SELECT | 17表 | 17表 |
| MAINTAIN | 0 | 0 |

anonも全権限0です。これは提示されたq3集計値と一致します。ただし、列権限・継承・RLSまで含む完全な本番同等性は未証明です。

直接書込のafter結果は次のとおりです。

| 操作 | 表権限拒否に到達 | 列不一致で未到達 |
|---|---:|---:|
| POST：38件 | 12件 | **26件＝13表×A/B** |
| PATCH：38件 | 22件 | **16件＝8表×A/B** |
| DELETE：38件 | 38件 | 0 |

**POSTだけでなくPATCHも不足しています。** 合計42書込は`PGRST204`で止まっており、認可試験の合格には数えられません。

POSTの12件は、前後とも403／42501ですが、本文が「RLS違反」から「表権限拒否」へ変化しています。**42501だけでは両者を区別できません。** afterの到達済み72書込は、本文も表権限拒否と整合します。

また、`changed_rows=0`は一連の操作前後の**正味件数不変**です。PATCHによる列変更を証明しません。応答は400文字で切断され、終了コードも変更件数だけで決まるため、未到達42件を失敗にしません。[直接試験の保存・判定](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/direct-write-check.cjs:25>)

`invites`・`tenant_memberships`のSELECTは、A/Bとも適用前後403です。本番どおり元からSELECT権限がないことと整合し、今回の退行には当たりません。SELECT17表のうち実在自社行を読めた正例は`sites`・`tenants`だけです。

全体試験の同一性も限定が必要です。r4-post02A→r4-prodlike-postAでは、**RPC結果168行は同一、全198結果は7件相違**です。SELECT5件とapp_reportsのPATCH／DELETE2件が200空→403となり、ACL是正と整合します。両方とも(A)適用後であり、同一本番相当ACLでの(A)前後ペアではありません。

| X-08③の条件 | 再判定／本番適用前に残る条件 |
|---|---|
| 1．本番相当権限 | **表レベルは充足。** 列ACL・実効列権限・継承・RLS policyを照合する |
| 2．19表×A/B直接書込 | **一部。** POST13表・PATCH8表を表別の有効payloadで補試験し、各操作前後の行全体・完全応答を保存する |
| 3．SELECT正例・他社拒否 | **一部。** 残る15表に実在A/B行を用意する。invites・tenant_membershipsの期待403は維持する |
| 4．RPC・同期・Storage回帰 | **一部。** 同一本番相当ACLの(A)前後で、schedule／masterの最終行・request・同期rev・B不変と必要なStorage経路を確認する |
| 5．正確な復旧・(B)分離 | **一部。** 適用前raw表／列ACL、grantor・grant option、復旧SQL、run ID・hash・適用順を固定する。(B)は対象外を維持する |

直接試験の時刻はafterAがbeforeAより先です。各ラベルの挙動は各ACL状態と整合しますが、**適用順と採取ファイルの対応は不確実**です。条件5の証拠対応で解消してください。

**4．適用時に採る証拠SQL**

以下は**未実行**です。適用前後に保存します。候補 #1の`audit_tenants`は、検証対象A/B/read_only会社のUUID配列を渡すpsql変数です。

候補 #1：5行。

```sql
SELECT p.oid::regprocedure fn,pg_get_userbyid(p.proowner) owner,p.proacl,p.prosecdef,p.proconfig,md5(pg_get_functiondef(p.oid)) md5,pg_get_functiondef(p.oid) ddl
FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
WHERE (n.nspname='public' AND p.proname=ANY(ARRAY['app_receipt_expire','app_receipt_expire_one','app_receipt_lock_ctx','is_member','app_receipt_gate','app_receipt_gate_base','can_write_business','session_alive','session_verified','app_session_within_life','receipt_list','receipt_reserve','receipt_upload_target','receipt_withdraw'])) OR (n.nspname='auth' AND p.proname IN ('uid','jwt')) ORDER BY 1;
SELECT jsonb_agg(to_jsonb(r) ORDER BY tenant_id,id) FROM public.app_receipts r WHERE tenant_id=ANY(:'audit_tenants'::uuid[]);
SELECT jsonb_agg(to_jsonb(q) ORDER BY tenant_id,request_id) FROM public.app_receipt_requests q WHERE tenant_id=ANY(:'audit_tenants'::uuid[]);
```

候補 #2(A)：5行。raw ACLはgrantor・grant optionを含む復旧元として保存します。

```sql
SELECT c.oid::regclass tbl,c.relowner::regrole owner,c.relacl,c.relrowsecurity,c.relforcerowsecurity FROM pg_class c WHERE c.relnamespace='public'::regnamespace AND c.relkind IN ('r','p') ORDER BY 1;
SELECT a.attrelid::regclass tbl,a.attnum,a.attname,a.attacl FROM pg_attribute a JOIN pg_class c ON c.oid=a.attrelid WHERE c.relnamespace='public'::regnamespace AND c.relkind IN ('r','p') AND a.attnum>0 AND NOT a.attisdropped ORDER BY 1,2;
SELECT c.oid::regclass tbl,r.role,p.priv,has_table_privilege(r.role,c.oid,p.priv) table_ok,CASE WHEN p.priv IN ('SELECT','INSERT','UPDATE','REFERENCES') THEN has_any_column_privilege(r.role,c.oid,p.priv) END any_column_ok FROM pg_class c CROSS JOIN (VALUES ('anon'),('authenticated')) r(role) CROSS JOIN (VALUES ('SELECT'),('INSERT'),('UPDATE'),('DELETE'),('TRUNCATE'),('REFERENCES'),('TRIGGER'),('MAINTAIN')) p(priv) WHERE c.relnamespace='public'::regnamespace AND c.relkind IN ('r','p') ORDER BY 1,2,3;
SELECT * FROM pg_policies WHERE schemaname='public' ORDER BY tablename,policyname;
SELECT r.rolname,r.rolinherit,r.rolsuper,r.rolbypassrls,(SELECT jsonb_agg(to_jsonb(m)) FROM pg_auth_members m WHERE m.member=r.oid) memberships FROM pg_roles r ORDER BY r.rolname;
```

SELECTの`any_column_ok=true`は、表SELECT権限からも成立します。取消後の期待値は、**書込系の実効表・列権限がfalse、SELECT17表維持、anon0、MAINTAIN0**です。