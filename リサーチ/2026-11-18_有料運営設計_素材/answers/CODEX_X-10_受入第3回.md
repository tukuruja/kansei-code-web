① **全体試験 r6：不合格。社外5社の無料試用開始前の水準にも未達。**  
② **候補 #1：条件付き継続。越境 UPDATE の遮断は確認。証拠保存・依存定義・適用／復旧手順が残る。**  
③ **候補 #2(A)：条件付き継続。適用後の直接書込遮断は確認。権限同等性・正常系回帰・復旧証拠が残る。**

**候補 #1：本番適用前に残る条件〔4件〕**

1. 比較に使った A／B／read_only 会社の前後 snapshot 本体を保存する。ケース1のA、read_only時のA/B、正常対照・ケース3などが不足。
2. session・lock・gate・認可系、`auth.uid/jwt` の定義・所有者・ACL・設定・hashを、試験時点と対応付ける。
3. docs/10 §1に、依存関数を含む適用前後の期待値・中止基準・行データの証拠・run/hashを明記する。**一覧表示でも更新が起き得ることを訂正する。**
4. 適用直前の2関数DDLを復旧元として固定し、適用／復旧を行う具体的なトランザクション、失敗時の処理、所有者・ACL・復旧後MD5の確認を確定する。

**候補 #2(A)：本番適用前に残る条件〔5件〕**

1. 列raw ACL・実効列権限・ロール継承・RLS状態を補い、本番policyと手元環境を対応付ける。
2. `migration_issues` のbigint IDを修正し、型不正も未到達として失敗判定する。各書込操作直後の行全体を保存する。
3. SELECT対象17表について、Aの残8表とBの実在行を用意し、自社正例・他社拒否を確認する。
4. 同一ACL・同一試験版の(A)前後で、RPCの最終行・request・同期rev・B不変と、必要なStorage経路を確認する。
5. 適用直前ACLからgrantor・grant optionを含む復旧SQLを確定し、run/hash・適用順・中止／復旧条件を固定する。

YOTEI-OPS-20261118／X-10。保存ファイルの読み取り・静的照合・JSON再集計・hash再計算を実施しました。**DB接続、試験再実行、製品コード編集、本番変更は行っていません。** 指定5ファイルのSHA256はHASHESの記載と一致しました。

**1．全体試験 r6**

まず、申告値を次のように訂正します。[保存JSON](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/out/xtenant-result-r6.json:2>)

| 項目 | 保存証拠による値・意味 |
|---|---|
| 結果数 | 294。未送信のn/a 48件を含み、実送信は246件 |
| LEAK／CHANGED／ERROR | 保存判定では0。ただし変更検出に欠陥が残る |
| 必須対照 | **38本すべて成功。39本ではない** |
| 成功認定対照 | 62／88本 |
| 未検証 | **80結果。56件ではない** |
| 未検証80の内訳 | generic拒否56結果＋専用caseの疑問符付き24結果 |
| genericCases | 46 RPC。未検証結果数とは別単位 |
| 正常対照未認定 | 26本。未検証80件とは別に確認が必要 |

X-09の8件は以下の到達点です。

| X-09指摘 | 再判定 |
|---|---|
| 1．対照にもLEAK・5xx・変更判定 | **充足。** 対照の漏えい・5xx・B変更をverdictと終了判定へ反映した |
| 2．n/a分離・実在fixture | **一部改善。** 専用caseは31→42本、旧11本の対象呼出しも追加。ただし正常対照不成立が残り、任意cursorと実参照不足の分類も粗い |
| 3．資料庫confirmの正常対照 | **未解消。** `site_library_confirm_upload`は正常対照も403／`intake_closed`。実document・file・有効trialがない |
| 4．関係表比較・snapshot保存・idB時のA | **未解消。重大。** tenant_idなし表の比較は呼出し後同士。対照では比較せず、idB時のA変更も検査しない。snapshot本体も未保存 |
| 5．参照を1項目ずつBへ変更 | **未解消。** 日報のsite／scheduleは一括B指定。importにはworkerだけBのケースがない |
| 6．領収書日付・worker実リンク・RPC別期待値 | **一部改善。** 日付修正と実領収書3行の正常読取、RPC別期待値は確認。B workerの実リンクがなく、unlinkは依然`unlinked:0` |
| 7．generic・正常payload／状態 | **一部改善。** generic57→46本。ただし未検証総数は81→80件。正常対照未認定26本が残る |
| 8．役割・停止・失効・再送・ロック待ち | **未追加。** 全体試験の呼出者は検証済みowner。領収書専用試験の一部状態確認では全体を代替できない |

重大な比較不備は、HTTP呼出し後に`g0 = gsnap()`を取得し、その直後の`gsnap()`と比較している点です。**呼出しによる変更は既に終わっているため検出できません。** 対照・idB時のA比較にも不足があります。[該当処理](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/xtenant-check.cjs:155>)

正常対照不成立には、fixtureの状態・順序の問題もあります。

- `join_request_decide`：先行するcancelと同じ申請を使い、`not_pending`。
- `receipt_commit`：専用receipt3はあるが検証済み状態でなく、`not_verified`。
- `receipt_view_target`：submitted限定経路にpending_uploadを渡し、`not_found`。
- `site_library_confirm_upload`：上記の`intake_closed`。

**残る不足：優先順6件**

1. global／A／Bを各呼出し直前・直後で比較し、対照とidB時のAも対象にする。対象表・前後hash／実値を保存する。
2. 資料庫・領収書・参加申請の正常状態を作り、fixture共有による先行変更を除いて正常対照を成立させる。
3. 日報のsiteだけB／scheduleだけB、importのworkerだけBを追加する。
4. B worker実リンクの解除正例と越境拒否を確認し、n/aをRPC仕様に沿って再分類する。
5. generic46本・正常対照未認定26本を、有効payload・状態・RPC別期待値へ置き換える。集計を未検証80・必須対照38へ訂正する。
6. 無料試用で公開する経路について、6役割・所属停止・会社状態・セッション失効・必要な再送／ロック待ち中の失効を確認する。

**これらは無料試用前に必要な会社分離・認可の証拠です。有料化前へ先送りする判定にはできません。** 社外5社・無料・【試験】データでも、今回の検出不備は残ります。

**2．候補 #1**

| X-09②の条件 | 再判定 |
|---|---|
| 3．read_only・not_after・session削除 | **今回の保存実結果では充足。** 誤比較は修正。requests・未期限行維持も確認。session削除後はA全体不変 |
| 4．RPC別fixture・A/B全列＋requests・snapshot | **一部充足。** ケース1にA比較assertを追加。ただし保存はBだけ。read_onlyはRだけ、not_after・session削除はAだけ。正常対照・ケース3にsnapshot本体がない |
| 5．版・依存定義・所有者／ACL・復旧 | **一部充足。** script／SQL hashはJSON・現ファイルと一致。9関数のMD5はhelper2本だけ変化。他7本不変。session系依存の実行時metadataと復旧対応が残る |

preではケース1の4 RPCだけ不合格、postでは9ケース合格です。保存実値でも、preのB期限切れ行の更新と、postのB不変を確認しました。[試験結果](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/out/receipt-post.md:2>)・[snapshot保存処理](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/receipt-expire-check.cjs:40>)

read_only・not_afterの差分assertは既存行だけを走査し、新規追加を検出しません。また変更0件も許容します。今回は保存snapshotを再比較して、期限切れ1行の`status`・`fail_reason`・`updated_at`だけの変更を確認できるため、**条件3は今回の実結果に限定して充足**とします。

docs/10 §1には次の不足があります。

- **「本番・読み取りだけ：一覧を開く」は不正確。** `receipt_list`はexpire処理を呼び、期限切れ行を更新し得ます。更新を伴う確認操作として、前後のreceipts／requestsを採取する必要があります。[docs該当箇所](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/docs/10_本番適用案_候補1_2A.md:24>)
- 「セッション失効なら先行更新が止まる」は広すぎます。session行削除と、行が残るnot_after超過を区別してください。
- 採取SQLにlock・can_write・session寿命系、`auth.uid/jwt`、`proconfig`が不足しています。
- 冒頭の「1文ずつ」と「2文を1トランザクション」を整合させ、復旧後のmetadata／MD5確認まで具体化する必要があります。r2表記もr3とrunへ更新が必要です。

**3．候補 #2(A)**

| X-09③の条件 | 再判定 |
|---|---|
| 1．本番相当権限 | **表レベルは充足、全体は一部。** 列ACL・継承・手元policyとの対応が未証明 |
| 2．19表×A/B直接書込 | **一部充足。** afterは114 HTTP書込すべて表権限拒否。beforeには型不正2件が残る |
| 3．SELECT正例・他社拒否 | **一部充足。** A正例9表。残8表は空。B実在fixtureはsites／tenantsだけ |
| 4．RPC・同期・Storage回帰 | **未充足。** 同一ACLで(A)前後を取得したのはdirect試験。全体r6の前後ペアはない |
| 5．正確な復旧・(B)分離 | **一部充足。** 採取順・hash・(B)分離は改善。raw ACLと実行可能な復旧SQL、run対応が残る |

直接試験の正確なHTTP内訳は次のとおりです。

| 状態 | 200空応答 | 403／42501 | 型不正400／22P02 |
|---|---:|---:|---:|
| beforeA | 64 | 48 | **2** |
| afterA | 0 | **114** | 0 |

「38」は19表×A/Bの**組数**で、各組にPOST／PATCH／DELETEの3操作があります。beforeの`migration_issues` POSTは、bigintの`id`へUUIDを設定して失敗しています。`unreached`が`PGRST*`だけを集計するため、**未到達0・終了0という誤判定**になります。[型生成](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/direct-write-check.cjs:14>)・[未到達判定](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/direct-write-check.cjs:42>)・[保存エラー](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/out/direct-prodlike-beforeA.json:956>)

行全体と完全応答の保存は改善しています。ただし比較は各組のPOST→PATCH→DELETE→GET全体の前後であり、各操作直後の比較ではありません。

q7／q13で代替できる範囲は以下です。

| 証拠 | 代替可否 |
|---|---|
| q7 | **本番policy本文の基準として利用可。** 手元との一致・RLS有効状態・試験時点の同一性は別途必要 |
| q13 | 所有者・invoker本文・遅延トリガの補足に利用可 |
| 列raw ACL・実効列権限 | **q7／q13では代替不可。採取していない** |
| ロール継承 | **q7／q13では代替不可。membership・継承設定を採取していない** |

実効権限には直接付与・PUBLIC・所属ロール経由が関係します。表集計だけで権限経路と正確な復旧元を確定することはできません。[PostgreSQL公式仕様](https://www.postgresql.org/docs/17/sql-revoke.html)

AのSELECT不足8表は、`business_partners`、`catalog_items`、`daily_report_lines`、`estimate_lines`、`migration_issues`、`schedule_resources`、`site_contract_items`、`worker_private`です。`invites`・`tenant_memberships`の前後403は期待どおりです。

docs/10 §2では、以下を修正する必要があります。

- **「本番相当ACLで全体試験294結果同一」は裏付け不足。** 今回のdirect前後ペアと、r6単独結果を区別する。
- 表ACL・件数集計に、列ACL・実効列権限・継承・policy／RLS状態を追加する。
- 画面確認を、保存対象・期待値・再読取・同期・証拠・失敗時中止条件まで具体化する。
- 復旧を雛形参照で終えず、適用直前ACLに対応する実行可能SQLへ確定する。[docs §2](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/docs/10_本番適用案_候補1_2A.md:30>)

次の受入対象は、全体試験の比較不備と正常対照を修正した版、および上記条件を埋めた候補別証拠・docs/10です。候補 #1 の限定修正は、固有条件を満たして個別の本番承認へ進められます。無料試用開始の受入は継続して未達です。