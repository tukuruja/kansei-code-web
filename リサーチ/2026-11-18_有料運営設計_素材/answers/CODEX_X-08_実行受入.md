① **不合格：会社間分離の実行試験 r4** — 全体の実行受入には未達です。  
② **条件付き：修正候補 #1** — 今回再現した越境UPDATEの遮断は確認できました。  
③ **条件付き：修正候補 #2(A)** — 対象19表のREVOKEは確認できましたが、本番相当の権限試験には未到達です。

YOTEI-OPS-20261118／X-08。指定の保存資料を審査しました。DB接続・試験の再実行・製品コード編集は行っていません。上記は本番適用の可否とは別の判定です。

**1．r4の集計と、n/a・ok-noleakの評価**

まず、依頼文と保存証拠に相違があります。3組とも未検証総数は**77ではなく85件**です。[保存済み集計](/Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/out/xtenant-result-r4-post02A.md:3)

| 項目 | 確認結果 |
|---|---|
| LEAK／CHANGED／ERROR | 判定上は各0。ただし後述の判定迂回・比較範囲の制限あり |
| 必須対照 | 19本すべて成功 |
| `denyAuth` | 55件。ただし入力不正等の疑問符付き6件を含み、未検証と重複 |
| `n/a` | 52件。全件を正当な対象外とは認められない |
| `ok-noleak-nochange` | 4件。観測範囲での無漏えい・B不変に限定 |
| 未検証 | generic分類77件＋専用caseの疑問符付き6件＋入力不正2件＝**85件** |
| `genericCases=69` | generic入力を使ったRPCの本数。77・85は結果件数 |

したがって、「認可拒否55件・残り未検証77件」という読み方は不正確です。`calls=198`も実HTTP呼出数ではなく、未送信のn/aを含む結果行数です。

**n/aの方針は妥当ですが、実装に漏れがあります。** ID引数のない一覧RPCでidBを省くことは妥当です。一方、検出対象がBのsite／worker／schedule／reportの4種類だけなので、`p_user=B`を生成する次の5本もn/aになります。

- `deactivate_member`
- `member_reactivate`
- `member_set_name`
- `member_set_role`
- `member_unlink_worker`

領収書等の実在B行を用意せず、ランダムIDになったため省略された経路もあります。**「対象IDがない」と「必要なfixtureがない」は分ける必要があります。** [対象判定](/Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/xtenant-check.cjs:129)

ok-noleakの4件は、次の限定評価です。

| RPC・応答 | 評価 |
|---|---|
| `receipt_list`：空一覧 | この応答にB情報はない。ただし領収書fixtureがなく、実在領収書の分離試験には不足 |
| `receipt_ocr_gate`：`schedule_not_found` | 対象不成立として妥当な期待値にできる。正常A対照も成立 |
| `report_unapprove`：`not_approved` | 未承認状態で操作が進まなかっただけ。承認済みB日報の試験が必要 |
| `report_unlink_receipt`：`already=true` | 実在リンクの解除試験になっていない。実リンクを用意する必要あり |

後ろ2本は正常対照も不成立です。4件とも**一般に無害とは断定できません**。また、idBで`CHECK*`なら一律okへ変換する処理は広すぎます。RPC別の期待応答へ限定すべきです。[判定処理](/Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/xtenant-check.cjs:133)

**2．generic入力による拒否の意味と、追加試験の優先順位**

generic分類77件の内訳は次のとおりです。

| 応答分類 | 件数 |
|---|---:|
| `forbidden` | 48 |
| `deny-auth` | 6 |
| false／empty | 3 |
| `not_member` | 1 |
| `invalid` | 12 |
| `not_found` | 7 |

`forbidden`は、**今回の入力に対して拒否応答を返した証拠**です。「すべて入力不正で止まっただけ」と扱うのも誤りです。48件中19件は自社対照が成功しており、比較証拠もあります。

ただし、正常payload・実在対象・正しい状態・再送分岐まで認可が効く証明ではありません。自社対照も`invalid`のRPCや、存在しない申請IDで`forbidden`となったRPCは特に限定的です。また、`site_library_rpc`のidB側403は`library_disabled`であり、会社境界による拒否の証明にはなりません。

追加するRPC別ケースは、優先順で次の10件です。

| 優先 | RPC | 追加するケース |
|---:|---|---|
| 1 | `receipt_reserve` | 有効payloadで正常予約、期限切れ・未期限行、使用済みrequest再送 |
| 2 | `receipt_upload_target` | 実在A/Bのpending・failed領収書。A同意済みでB IDを指定 |
| 3 | `receipt_withdraw` | 新規requestと既存requestを分離し、実在B領収書への操作を確認 |
| 4 | `site_library_confirm_upload` | 正しいdocument等を含む入力。現在の`document_required`を解消 |
| 5 | `site_library_rpc` | library有効状態で、正規actionと実在document／versionを使用 |
| 6 | `schedule_save_imported` | 正常import対照。siteだけB、workerだけBを個別指定 |
| 7 | `member_set_role` | 有効な役割値と実在会員を使用。B本人IDをn/aにしない |
| 8 | `join_request_cancel` | A本人の申請とB本人の実在pending申請を分けて確認 |
| 9 | `report_unapprove` | 承認済みB日報・正しい版で取消を試す |
| 10 | `report_unlink_receipt` | 実在するBの日報―領収書リンクで解除を試す |

共通条件は、正常対照を先に成立させ、参照を1項目ずつBへ替え、各呼出し前後のA/B・関係表・requestを比較することです。

**3．X-06の判定抜け5件は、全面解消していません**

| 指摘 | r4の到達点 |
|---|---|
| RPC別引数・成功値 | **一部解消。** 保存系6本と必須対照19本は成立。69RPCはgenericのまま |
| `session_verified` | **正常ownerは解消。** login_codes検証済み行・同意を準備。6役割、停止会員、会社状態、失効状態の横断試験は残る |
| idB期待値 | **一部解消。** IDなし一覧の扱いは改善。B本人の見落とし、実在fixture、参照1項目だけB、再送が残る |
| SELF_ONLY | **未解消。** 共通の漏えい・故障判定と前後比較を迂回したまま |
| 前後比較・応答保存 | **一部解消。** 1クエリsnapshotは改善。対照前のB、A側、tenant_idなし関係表、直接INSERT、完全応答保存が不足 |

さらに、正常対照では送信時と保存時に`mkBody()`を別々に実行しています。そのため、保存bodyの新規ID・requestは実送信値と一致しません。実際にschedule_save等で保存bodyと応答のID不一致を確認しました。[対照送信・SELF_ONLY処理](/Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/xtenant-check.cjs:124)

snapshotも、**対照後からBのtenant_id付き表だけ**を比較します。「全状態が不変」という証拠ではありません。

**4．候補 #1：当該越境更新の遮断は確認できる**

保存結果では、次の変化が確認できます。

| 試験 | 修正前 | 修正後 |
|---|---|---|
| JWT=A・会社B、4 RPC | 全て`forbidden`だがB期限切れ行が`failed`へ変化 | 全て`forbidden`、B行は`pending_upload`維持 |
| 正常Bのlist | `ok` | `ok`、新しい期限切れ行は`failed`、未期限行はpending維持 |
| セッション削除後のA list | 先行更新あり | pending維持 |

したがって、**X-06で指摘した越境UPDATEは、今回実行した条件では閉じた**と認めます。[修正前](/Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/out/receipt-pre.md:6)・[修正後](/Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/out/receipt-post.md:6)

一方、退行なしの全面認定には不足があります。

- ケース3は`not_found`ではなく、**`forbidden(company_share_required)`**。Aに同意がなく、ID境界まで到達していません。
- 正常対照はlistだけで、reserve再送・target・withdrawの期待結果は未確認です。
- read_only・通常セッションのnot_after超過は未実施です。
- 比較対象は領収書の4項目だけで、request等は含みません。
- 専用試験の`pass`はケース3の正しい応答、ケース5、未期限行維持を十分にassertしていません。

全体試験のprefix→postfixは198結果が完全一致しています。ただし期限切れ領収書fixtureがないため、これは**限定した回帰証拠**です。修正前後で専用試験のfixture構成も異なり、実行時スクリプト版の同一性は不確実です。

**5．候補 #2(A)：取消効果はあるが、「実効0・SELECT17」は未実証**

SQLの(A)(B)分離、元ACLに基づく復旧方針は改善しています。q13により、所有者postgres、未取得invoker2本の純粋な文字列整形、遅延トリガ0も確認でき、X-07の該当未確認は解消しています。

しかし、指定フォルダに`02_effective_before.txt`はありません。あるのはACL文字集計の`02_effective_before_from_acl.txt`です。実効権限のafterは次の値です。[実効権限証拠](/Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/evidence_20261119/local_apply/02_effective_after.txt:1)

| ロール | 対象6権限 | SELECT | MAINTAIN |
|---|---:|---:|---:|
| authenticated | 各66表 | 85表 | 85表 |
| anon | 各85表 | 85表 | 85表 |

対象19表のauthenticated ACLは`arwdDxtm → rm`となり、**6権限の取消自体は確認できます**。ただし、手元全体で「6権限0・SELECT17だけ」にはなっていません。

直接RESTの結果も変化しています。

| 対象 | #2(A)前のPATCH／DELETE | #2(A)後 |
|---|---|---|
| sites・schedules・workers | 計6件とも200・空配列 | 計6件とも403・deny-auth |
| app_reports | 2件とも200・空配列 | 同じ |
| SELECT | 22件とも200・空配列 | 同じ |

正確には、**RPC結果は同一、直接書込6件は拒否が強化**です。全体結果が完全同一ではありません。[直接REST結果](/Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/out/xtenant-result-r4-post02A.md:211)

また、PATCH／DELETEの8件は`full[]`へ保存されていません。403の完全本文がないため、SQLSTATE=`42501`までは断定できません。SELECT22件も他社への空応答だけで、自社の許可行を引き続き読める証明には不足です。

**追加18表だけの差ではありません。** 手元では本番共通67表もACLが異なり、変更前は85表すべてでauthenticated・anonに全権があります。この差はフォルダ内の注意書きにも明記されています。[環境差の記録](/Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/evidence_20261119/local_apply/NOTE_local_vs_prod_grants.md:2)

追加表が依存関係を変えなければ#1の再現試験を直ちに無効にはしません。しかし、**#2(A)の本番相当ACL・直接REST回帰の判断には明確に影響します。**

なお、(B)は今回の受入対象外です。SQL追補の「明示global ACLなし＝新規関数のPUBLIC EXECUTEなし」は成立しません。標準初期既定と明示ACLの不在は別で、別受入に残します。

**6．本番適用前に満たすべき条件**

**候補 #1：5件**

1. Aにも必要な同意を入れ、ケース3で両RPCが`not_found`となることを確認する。
2. 正常対照にreserve再送・upload_target・withdrawを追加し、期待応答と最終状態を確認する。
3. read_only・not_after超過・セッション削除をassertし、残る自社先行更新の仕様を明記する。
4. 4 RPCそれぞれに初期化済み期限切れ行を用意し、呼出しごとにA/B領収書全列・requestsを比較する。
5. 試験スクリプト・SQLの版／hash、依存定義差分、復旧用DDL・所有者・ACLを対応付ける。

**候補 #2(A)：5件**

1. 共通67表のACL・列権限・継承・RLSを本番相当に揃え、追加18表を分離して前後実効権限を採取する。目標6権限0・SELECT17・anon0と、MAINTAIN残存有無を確認する。
2. 対象19表すべてでA/Bへの直接INSERT／PATCH／DELETEを試し、完全body・応答・SQLSTATE・前後行を保存する。
3. SELECT17表の自社正例と他社拒否を確認し、invites・tenant_membershipsの許可結果も比較する。
4. schedule_save・master_save等の対象行・request・同期rev・B不変を比較し、既存同期・Storageの必要経路を確認する。
5. 元の表／列ACL・grantor・grant optionを保存し、過剰付与せず復元できる手順を固定する。(B)は分離したままにする。

次の受入対象は、**判定処理と証拠保存の修正、#1の不足ケース、本番相当ACLでの#2(A)試験結果**です。現資料で実施順2・6全体の完了扱いには進めません。