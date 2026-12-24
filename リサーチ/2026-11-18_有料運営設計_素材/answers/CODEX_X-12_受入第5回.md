① **全体試験 r8＋役割横断：不合格。社外5社・無料・【試験】相当の無料試用開始前の水準には、まだ達していません。**  
② **候補 #1：条件付き継続。本番適用前の残条件4件。**  
③ **候補 #2(A)：条件付き継続。列ACL・SELECT正例は改善。本番適用前の残条件3件。**

**候補 #1：本番適用前に残る条件〔4件〕**

1. **手元：snapshot本体の不足を補う。** 同梱済みですが、ケース1のA、ケース3・正常対照、状態別ケースの比較対象すべては保存されていません。
2. **手元：依存metadataを試験runへ対応付ける。** 9関数の名前・MD5に加え、lock・session・gate・認可・`auth.uid/jwt`等の必要な依存について、本文・所有者・ACL・proconfigを固定する必要があります。
3. **手元：docs/10の行証拠と期待値を直す。** 全社件数・日時集計では、本人会社の特定行だけが変わったことを確認できません。会社・行・変更列を判別できる証拠と、依存metadataの中止基準が必要です。
4. **適用当日：基準一致・直前DDL保存・前後確認を行う。** 1トランザクション、rollback、直前DDLからの復旧、復旧後metadata・MD5確認の**手順は充足済み**です。当日の証拠が残ります。

領収書r3の修正効果とpost **9ケース合格は維持**します。前回から条件を追加した判定ではありません。[snapshot保存箇所](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/receipt-expire-check.cjs:36>)・[適用／復旧手順](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/docs/10_本番適用案_候補1_2A.md:16>)

**候補 #2(A)：本番適用前に残る条件〔3件〕**

1. **手元＋当日照合：実効列権限・継承・policy／RLSをrunへ対応付ける。** 本番q14の取得と、列ACL24件の手元前後一致は充足です。手元初期化SQLでも対象policy／RLSは対応していますが、今回runの実DB状態との結合は不確実です。
2. **手元：同一ACL・同一試験版で全体RPCの(A)前後ペアを保存する。** 最終行・request・同期rev・B不変・必要なStorage経路の確認が残ります。直接書込の前後ペアだけでは代替できません。
3. **手元＋当日：docsの期待値・中止／復旧条件を完成し、復旧SQLを適用前に固定する。** 当日の直前ACLからgrantor・grant option込みで生成します。現時点で復旧SQL実物はありません。SELECT列権限を維持する期待値も明記が必要です。

前回のfixture条件は**充足**です。対象17表のA/B実在行、自社SELECT正例18表、他社可視0行を確認しました。直接書込は前後とも114操作、後は**114件すべて403／42501**、保存対象行の操作ごとの変化も0でした。列ACLの正確な内訳はmembership 7列＋invites **15列**のSELECT、service_roleのUPDATE 2列です。[列ACL証拠](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/evidence_20261119/local_apply/04_colacl_prodlike_after_A.txt:1>)・[直接書込結果](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/out/direct-prodlike-afterA.md:1>)

**① 全体試験：まず集計を訂正します**

保存JSON・Markdown・run20ログは一致していますが、依頼文とは次の差があります。

| 項目 | 保存証拠の再集計 |
|---|---:|
| 結果数／実送信数 | 298／249 |
| 正常対照成功 | 85／88 |
| 必須対照成功 | **63／64** |
| 必須対照不成立 | **join_request_create 1本** |
| 未検証 | **55＝generic 17＋疑問符付き専用case 38** |
| genericCases | 21 RPC |
| n/a | 49＝引数上対象外44＋fixture不足5 |
| by-design | 5 |
| 保存判定のLEAK／CHANGED／ERROR | 0 |

「未検証17」はgeneric分だけの数字です。**必須対照65本成功も、現保存証拠では確認できません。** [r8集計](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/out/xtenant-result-r8.json:2>)

X-11の6作業は、次の到達点です。

| 作業 | 今回の判定 |
|---|---|
| 1．各呼出し前後のsnapshot・限定した変更除外 | **一部充足。** 実送信RPC 219件にはA/B各71表・global 14表の前後MD5があります。ただし直接SELECT 22件はsnapshotなし、PATCH／DELETE 8件はBだけです。試行記録の許容も行単位になっていません |
| 2．状態依存fixture・正常対照 | **大幅改善、一部残。** 資料庫confirm、領収書commit／view、参加申請decide等の正常対照は成立。下記3対照が未成立です |
| 3．worker実リンク・解除・mix 4件 | **今回保存結果の範囲で充足。** unlink正常対照は`unlinked:1`、越境は`unlinked:0`・B不変。mix 4件も具体的理由とA/B/global不変から妥当な拒否と認定します |
| 4．generic・正常payload・未検証解消 | **一部充足。** generic 46→21、正常対照62→85は前進。未検証の保存判定は55件残り、仕様別の確定が必要です |
| 5．n/a分類・必要な参照試験 | **一部充足。** 分類は追加済み。fixture不足5件には、任意cursorと実参照不足が混在しています |
| 6．役割・停止・失効・再送・待機中失効 | **一部充足。** 252件一致は確認。領収書12件は期待値なしで、再送・ロック待機中失効の横断試験は未実施です |

検出処理には、前回指摘の残りがあります。`app_join_attempts`は攻撃時も件数差による確認なので、同件数の既存行更新・削除と追加の相殺を検出できません。対照では同表全体を比較対象から除外しています。またidB時のA比較では、request表に加えて`master_change_log`・`schedule_sync_rev`も除外したままです。[比較・除外処理](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/xtenant-check.cjs:191>)

未成立3対照の説明も訂正が必要です。

- `company_share_accept`：**既に同意済みだからではありません。** `p_app_version='【試験】'`が許可文字の正規表現に合わず、`company_share_invalid`になります。
- `join_request_create`：直前の`join_code_issue／revoke`でA側コードが失効しています。有効コードでactive会員なら、本文上の応答は`already_member`です。
- `schedule_legacy_repair`：`invalid:payload_keys`のままで、有効payloadの対照がありません。

[同意処理の入力条件](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/rpc_defs_prod_20261118.sql:105>)

n/aの5件は`estimate_list`、`master_list`、`receipt_list`、`schedule_catalog_search`、`trade_master_save`です。後続対応では、cursor用途の2件を仕様上の扱いとして整理し、現場・予定フィルターや既存B工種を使う参照試験と区別してください。

役割横断は**入口の認可整合として252件一致を受入**します。ただし領収書12件は全件`expected=null`で、正常権限側も同意不足により拒否されています。資料庫は無効状態のcontextだけです。役割試験には応答内容の機密検査・前後snapshotもなく、拒否前の更新を検出できません。[役割試験の期待値・判定](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/roles-check.cjs:49>)

**by-design 5件：業務上の挙動は妥当、現在の包括的な許容判定は未受入です**

| 件数 | 判断 |
|---|---|
| code check 2件 | 有効コードを持つ本人に、申請先会社名・開示条件を返す挙動は妥当 |
| request create 2件 | 本人のB向け申請・開示記録の作成と、本人への会社名・request ID応答は妥当 |
| mine 1件 | 本人の申請履歴にBへの申請が出る挙動は妥当 |

これは会社IDの指定だけで成立する操作ではなく、有効コードによる限定的な開示・申請です。参加承認による所属付与とは区別できます。

ただし試験は、会社名以外の漏洩でも当該RPCならby-designに変更でき、申請2表についても**誰の行をどう変更したかを確認せず、表名だけで許容**しています。応答項目と、本人の申請行・開示行の期待差分に限定する必要があります。[許容判定](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/xtenant-check.cjs:203>)

コードの実装は**12桁の16進数、48bit**です。保存はSHA256、試行制限は本人単位で失敗5回／時・確認＋申請30回／時、期限は既定7日・最大30日です。再発行は旧コードを失効させます。複数アカウントを使った試行への制限は今回未検証です。[発行・制限処理](</Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/rpc_defs_prod_20261118.sql:406>)

**コード失効後も既存pending申請は残ります。** 一括取消は`p_cancel_pending=true`の場合で、承認処理はコードの現在の有効性を再確認しません。申請自体の期限は14日です。この仕様と、期限切れ・取消・再送・待機中失効の期待値を試験に固定する必要があります。

**無料試用開始前に残る作業〔優先順・最大5件〕**

1. 全呼出しのsnapshotを完成し、試行記録・A側変更・by-designの許容を行と変更内容で限定する。
2. 未成立3対照を直し、未検証55件とn/a不足5件を仕様別に確定する。
3. 役割試験の領収書12件・有効な資料庫・機密内容・副作用検査を補う。
4. 同一request再送、権限変更後の再送、ロック待機中の停止・降格・失効を確認する。
5. 候補 #1・#2(A)の上記残条件を満たし、run・hash・依存metadata・適用／復旧証拠を対応付ける。

今回は保存ファイルの静的照合・JSON再集計・SHA256再計算を実施し、指定6ファイルのhash一致を確認しました。**製品コード編集、本番・手元DBへの接続、DB試験の再実行は行っていません。**