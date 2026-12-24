① **全体試験 r7：不合格。社外5社・無料・【試験】相当の無料試用開始前の水準にも未達。**  
② **候補 #1：条件付き継続。本番適用前の残条件4件。**  
③ **候補 #2(A)：条件付き継続。直接書込 r3 の修正は確認。本番適用前の残条件4件。**

**候補 #1：本番適用前に残る条件〔4件〕**

1. **手元：** ケース1・3・正常対照・状態別ケースで、比較した A/B/read_only 会社の前後 snapshot 本体を保存する。
2. **手元：** session・lock・gate・認可・`auth.uid/jwt` と必要な推移依存の本文・所有者・ACL・proconfig・hashを試験runへ対応付ける。
3. **手元：** docs/10 の行証拠を会社別・行単位の差分が判別できる方法へ直し、依存metadataの期待値・中止基準を固定する。
4. **適用当日：** 基準との一致確認後、直前2関数DDLを復旧元として保存し、実行するトランザクションと前後確認を固定する。復旧時のmetadata・MD5一致確認も含める。

**候補 #2(A)：本番適用前に残る条件〔4件〕**

1. **手元＋当日照合：** 表別のraw／実効列権限・継承経路・policy本文・RLS状態を補い、本番と手元の対応を証明する。
2. **手元：** SELECT対象17表のA残7表とB各表に実在fixtureを用意し、自社正例・他社拒否を成立させる。
3. **手元：** 同一ACL・同一試験版の(A)前後で、RPC最終行・request・同期rev・B不変・必要なStorage経路を確認する。
4. **手元＋当日：** docsの期待値・中止／復旧条件・run/hash対応を完成し、直前ACL由来のgrantor・grant option込み復旧SQLを適用前に生成・固定する。

**①が無料試用開始前の水準に達するまでの作業〔優先順・6件〕**

1. 全呼出しの直前・直後を独立採取し、対照を含むA/B/global表別snapshotと、範囲を限定した変更除外を保存する。
2. 資料庫・領収書・参加申請の有効な状態を独立fixtureで作り、未成立の正常対照を通す。
3. B workerの実リンクを作り、解除の正常正例・越境拒否、追加mix4件のRPC別期待値を確認する。
4. generic46 RPC・正常対照未認定26本・未検証84結果を、有効payload・状態・仕様別判定で解消する。
5. n/a48結果を引数仕様・任意cursor・fixture不足に分け、必要な実参照試験を補う。
6. 無料試用で公開する経路の6役割・所属／会社停止・セッション失効・再送・ロック待ち中の失効を確認する。

YOTEI-OPS-20261118／X-11。保存ファイルの静的照合、JSON再集計、SHA256再計算を実施しました。**本番・手元DBへの接続、試験再実行、製品コード編集は行っていません。** HASHES指定の現行5ファイルはすべて一致しました。

**1．全体試験 r7：集計の正しい読み方**

| 項目 | 再集計・意味 |
|---|---|
| 結果数 | **298**。未送信n/aを含む |
| 評価対象の実送信数 | **250**。準備・認証用通信は別 |
| RPC実送信 | 220＝対照88＋tenantB82＋idB46＋mix4 |
| 直接操作 | 30＝SELECT22＋PATCH4＋DELETE4 |
| 未送信n/a | **48**＝会社引数なし6＋B IDなし38＋fixture-missing4 |
| 必須対照 | **38／38成功** |
| 成功認定対照 | **62／88**。未認定26＝専用case4＋generic22 |
| 未検証 | **84結果**＝generic拒否56＋専用caseの疑問符付き28 |
| genericCases | **46 RPC**。未検証結果数とは別単位 |
| LEAK／CHANGED／ERROR | 保存判定では0。ただし検出・保存不足が残る |

`denyAuth=103`は認証拒否103件ではありません。`deny`で始まる判定の集計で、疑問符付き未検証28件も含みます。未検証80→84は追加mix4件による増加です。[保存結果](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/out/xtenant-result-r7.md:3>)

X-10の残り6件は、次の到達点です。

| X-10指摘 | r7の再判定 |
|---|---|
| 1．各呼出し前後のglobal/A/B比較・保存 | **一部改善、未充足。** global取得は呼出し前へ修正。対照の比較・idB時のA比較も追加。ただし下記の保存不足・除外範囲が残る |
| 2．資料庫・領収書・参加申請の正常状態 | **未解消。** confirmは`intake_closed`、commitは`not_verified`、viewは`not_found`、join decideは`not_pending` |
| 3．参照1項目だけB | **追加実施を確認。** 日報siteのみ／scheduleのみ、予定workerのみ、取込workerのみの4件。取込sourceも通常対照とは別。ただし4件とも未検証判定のまま |
| 4．B worker実リンク・n/a分類 | **未解消。** unlink正常対照は依然`unlinked:0`。実リンクfixtureがなく、n/a分類も継続課題 |
| 5．generic・正常payload・集計 | **未解消。** generic46本・正常対照未認定26本は変わらない。未検証は84結果 |
| 6．役割・停止・失効・再送・ロック待ち | **未追加。** 全体試験の呼出者は検証済みownerのまま |

特に、今回の申告と実装・保存内容には以下の差があります。

- **A/Bのbeforeは各呼出し直前ではありません。** RPCごとに一度採取し、tenantB→idB→mixで共有しています。`full[].snap`があるのは攻撃132呼出しだけで、対照88・直接操作30にはありません。globalは単一hashの`global_before`だけで、表別hash・`global_after`が未保存です。[比較・保存処理](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/xtenant-check.cjs:155>)
- **idB時のA比較はrequest表以外も除外しています。** `master_change_log`と`schedule_sync_rev`も対象外です。今回の保存値で両表の実差分はありませんが、除外設計は残ります。[除外処理](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/xtenant-check.cjs:166>)
- **本人の試行記録追加を許容する考え方は妥当ですが、表全体の除外は広すぎます。** 対照では試行増分を採取せず、攻撃でもA/Bの件数差だけです。既存行更新などは判別できません。例外は当該2 RPCの本人行追加に限定する必要があります。今回保存された増分は`join_request_create/tenantB`のA＋1・B0です。[試行記録の扱い](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/xtenant-check.cjs:140>)

追加mix4件は、保存A/B hashがすべて不変で、応答理由も`site_not_found`・`schedule_not_found`・`resource_worker`でした。**追加自体は確認できましたが、RPC別の期待値として合格認定する作業が残っています。**

**2．候補 #1：X-10の4条件の仕分け**

| X-10条件 | docs訂正で埋まった部分 | 残る区分 |
|---|---|---|
| 1．snapshot本体保存 | 領収書r3据置のため追加なし | **手元。** ケース1のA、read_only時のA/B、ケース3・正常対照などが未保存 |
| 2．試験時点の依存metadata | 採取対象にlock・session・auth系とproconfigを追加 | **手元＋当日。** 試験JSONは9関数の名前・MD5のみ。実行時本文・所有者・ACL・設定との対応が不足 |
| 3．期待値・中止基準・行証拠 | helper前後MD5、中止基準、一覧表示でも更新する旨を訂正 | **手元。** 行証拠の採取方法と依存metadataの期待値に不足 |
| 4．直前DDL固定・適用／復旧 | 1トランザクション、rollback、直前DDL保存、復旧後metadata・MD5確認を明文化 | **手順訂正は充足。当日の証拠待ち** |

docsの重要な残りは、**全社のstatus別件数・min/maxとrequest総件数だけでは「本人の会社のpending_upload→failedだけ」を確認できない**点です。会社・行・変更列を判別できる証拠へ補強が必要です。[docs §1](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/docs/10_本番適用案_候補1_2A.md:18>)

領収書r3の越境更新遮断・post9ケース合格は維持します。read_only・not_after・session削除の条件3も、X-10どおり**今回の保存実結果に限定して充足**です。r7のMD5 snapshot追加は、領収書専用試験に不足するsnapshot本体の代替にはなりません。[領収書試験](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/receipt-expire-check.cjs:40>)

**3．候補 #2(A)：X-10の5条件の仕分け**

| X-10条件 | 今回の到達点・残る区分 |
|---|---|
| 1．列ACL・継承・RLS／policy対応 | **未充足。** docsに採取計画は追加。ただし実効列権限・継承経路全体・policy本文・手元対応が不足。手元で補完し当日照合 |
| 2．bigint・未到達判定・操作直後保存 | **今回の実結果では充足。** 型不正0、未到達0、操作直後の全行保存・不変を確認 |
| 3．SELECT自社正例・他社拒否 | **一部改善。手元作業。** Aは9→10表、残7表。B実在fixtureはsites／tenantsだけ |
| 4．RPC・同期・Storage前後 | **未充足。手元作業。** direct前後と全体単独結果を区別した訂正は確認。全体試験の前後ペアは未実施 |
| 5．復旧SQL・run/hash・中止条件 | **一部改善。** 適用前生成・(A)/(B)分離・適用順は明記。手元で手順を完成し、当日直前ACLから復旧SQLを固定 |

直接r3の正確な内訳は次のとおりです。

| 状態 | 書込HTTP数 | 200空応答 | 403／42501 | 型不正 |
|---|---:|---:|---:|---:|
| beforeA | 114 | 64 | 50 | 0 |
| afterA | 114 | 0 | **114** | 0 |

**38は19表×A/Bの組数**です。GET込みでは各152操作。前後両runの保存行を操作順に再比較し、全操作で変化0でした。beforeの403／42501にはRLS拒否も含むため、50件すべてを表権限拒否とは読みません。after114件は表権限拒否です。[before結果](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/out/direct-prodlike-beforeA.md:1>)・[after結果](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/out/direct-prodlike-afterA.md:1>)

SELECT正例の残7表は、`business_partners`、`catalog_items`、`daily_report_lines`、`estimate_lines`、`schedule_resources`、`site_contract_items`、`worker_private`です。`migration_issues`は今回成立しました。

docsの採取SQLは、raw列ACLを追加していますが**実効列権限がなく**、ロールは直接membershipのみ、policyは`qual／with_check／permissive`がありません。また、動作確認の全社件数だけでは最終行・request・同期rev・B不変を証明できません。[docs §2](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/docs/10_本番適用案_候補1_2A.md:39>)

q7はpolicy本文の基準、q13は所有者・invoker・遅延トリガの補足として使えます。列権限・継承・手元との一致の代替にはなりません。復旧SQLは現時点で未生成であり、**生成計画の記載と実物完成は別状態**です。

なお、直接r3の`changed_by_op`は保存されていますが終了判定に未使用です。今回は全保存値が不変なので受入結果を覆しませんが、次版では一時変更後に元へ戻る場合も失敗にする必要があります。[操作保存・終了判定](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/direct-write-check.cjs:38>)

次の受入対象は、上位6作業を反映した全体試験と、候補別の手元証拠です。候補の限定修正の受入と、無料試用開始の受入は引き続き別判定です。