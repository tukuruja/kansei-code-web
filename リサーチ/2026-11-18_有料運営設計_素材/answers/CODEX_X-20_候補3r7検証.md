**判定①：候補r7＋#3b（9 RPC）は「条件付き受入」です。X-19の製品修正2群はコード上で閉じています。本番適用前に、手元の試験・証拠補完と、当日の版固定承認・直前照合・適用実証が必要です。**

**判定②：X-15①の既知の「製品の安全上の不足」は、手元候補r7の実装としては閉じたと判定します。ただし本番未適用のため、無料試用開始前の最終合格は未了です。残りは主に試験の形式と本番反映の実証です。**

X-20として指定資料を静的監査・オフライン再集計しました。製品コード・ファイルの変更、本番・手元DBへの接続、DB試験の再実行は行っていません。

X-19の4条件の到達点は次のとおりです。

| 条件 | 判定・根拠 |
|---|---|
| 手元① pipelineの認可漏れ | **実装・追加2競合とも受入。** 現場名検索が待機後0行でも216行で無条件再判定。現場なし・担当者ありも、INSERT直後243行／UPDATE直後255行でRAISEします。担当者ID指定・名前補完の両経路を覆います。 |
| 手元② 所属管理3関数の操作固有条件 | **実装は受入、実測は一部補完が必要。** `member_set_role`326行はowner限定、`member_reactivate`364行はoffice対象のowner限定、`member_set_name`388行は他人の名前変更条件まで再評価します。 |
| 手元③ 試験・証拠の形式 | **一部充足。** pre/post同一試験版、候補・結果のSHA、9関数md5は整合。ただし比較ハッシュ本体と、再送・r11各runへの9関数md5の対応が不足しています。 |
| 当日④ 本番適用実証 | **未了。** 版固定承認、直前定義・依存条件照合、復旧DDL保存、9関数一括適用、前後採証・動作確認が残ります。 |

根拠：[r7のpipeline部分](/Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/fix-candidates/03_recheck_after_lock_r7_9rpcs.sql:208)、[所属管理部分](/Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/fix-candidates/03_recheck_after_lock_r7_9rpcs.sql:302)。

追加RAISEの`42501`を成功応答へ変換するハンドラーはありません。`schedule_save`の捕捉対象は`unique_violation`だけです。したがって追加RAISEへ到達すれば、先行DMLとトリガー更新を含む当該RPCの変更を取り消す設計です。保存結果でも、書込後拒否ケースの行不変判定を確認しました。ただし後述のハッシュ未保存により、その比較の独立再計算はできません。[PostgreSQL例外処理仕様](https://www.postgresql.org/docs/17/plpgsql-control-structures.html#PLPGSQL-ERROR-TRAPPING)

応答は、書込前拒否が従来の`200/forbidden`、書込後の失効検出が`HTTP 403・SQLSTATE 42501・message=forbidden`です。[PostgRESTの対応仕様](https://docs.postgrest.org/en/v12/references/errors.html#http-status-codes)とも整合します。SQL冒頭4行で訂正されていますが、13行の旧「応答・順番・鍵の順序は変えない」は説明上の矛盾として残っています。

r6→r7では新たな鍵取得がなく、**具体的な新規デッドロック循環は検出していません**。全writerを含む不存在の証明まではしていません。原本からの累積差には、現場行の先行ロックと`member_reactivate`のworkers先行ロックがあるため、原本と鍵順序不変とは扱いません。

9関数の原仕様については、次を確認しました。

| 対象 | 保持・変更の評価 |
|---|---|
| `schedule_save`／`schedule_delete` | 受付・版競合・移行済み判定・正常応答を保持。待機後再認可と書込後取消を追加。 |
| `pipeline_save`／`pipeline_delete` | 採番・補完・版競合・現場状態連動・再送を保持。指定されたNULL経路も保護。 |
| `member_set_role` | 自己変更禁止・owner対象禁止・owner限定条件を保持。 |
| `member_reactivate` | active時の再試行応答・inactive条件・office対象owner限定を保持。 |
| `member_set_name` | 本人変更と、役割別の他人変更条件を保持。 |
| `invite_revoke` | 使用済み招待・owner限定条件を保持。後段の新たな待機経路は保存定義から確認されず、新規確定不具合には数えません。 |
| `site_library_rpc` | restore、read_only時download許可、prepare拒否を保持。cfg再読・公開範囲再判定も維持。 |

全9関数で署名・`jsonb`戻り型・PL/pgSQL・`SECURITY DEFINER`・空の`search_path`を保持しています。

競合試験r7の修正方式は妥当です。

- `revokeInHolder`は、保持取引自身が失効・降格し、COMMITと同時にRPCへ見せる構成です。X-19で示した成立形と一致します。
- `baselineInHolder`は、保持側の現場名変更・降格・同期rev更新を含む状態を基準にします。待機中RPCの未確定変更は保持側から見えないため、不正な先行書込を基準へ取り込んで隠す構造ではありません。[PostgreSQLの可視性仕様](https://www.postgresql.org/docs/17/transaction-iso.html#XACT-READ-COMMITTED)
- 解放条件は`commitHolder || revokeInHolder`であり、ROLLBACKによって降格まで消す誤りは修正済みです。
- 現場なし・担当者ありはworkers行の`FOR UPDATE`へ変更され、外部キー確認を待たせる対象として妥当です。

[試験コードの該当箇所](/Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/lockwait-check.cjs:62)と保存JSONの再集計は、次の結果でした。

| 検査 | pre | post |
|---|---:|---:|
| ケース数・正常対照成立 | 26 | 26 |
| 鍵保持 | 26 | 26 |
| 保持PIDへの待機 | 24 | 26 |
| 拒否 | 0 | 26 |
| 比較対象行不変の判定 | 6 | 26 |

**preの「26件すべて通った」は、安全性試験としては26件不合格という意味です。** 未修正版で処理・情報返却が通る負対照になります。ただし名簿行2件は待機せず完了しており、その待機点での失効後処理の実証には使えません。

postは18件`200/forbidden`、7件`403/forbidden`、1件`403/library_disabled`。別枠対照3件はrestore=`200/ok`、read_only download=`200/ok`、prepare=`403/read_only`です。[post結果](/Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/tests/out/lockwait-post-r7.md:1)

ただし、次の実測範囲は区別が必要です。

**`member_reactivate`の同期rev待機後・owner限定の実測はありません。** 既存のoffice対象降格ケースはworkers行待機で、`200/forbidden(owner_only)`による書込前拒否です。書込後364行は静的確認で受入とし、同期rev待機中の降格競合を補完条件に残します。

証拠対応表のSHA256は**12/12一致**。原本・revert・r7の9関数md5も保存値と一致しました。再送は15/15合格。r11は**298件の対象・HTTP・判定・対照状態がr6と同一**で、実送252＋n/a46、bad 0、対照88/88、必須64/64でした。既存未確定1件は`join_request_cancel／tenantB／deny-200(not_found)?`で、`XT_EXIT=2`はこの終了仕様によるものです。[証拠対応表](/Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/evidence_20261119/local_apply/R7_EVIDENCE_MAP_20261205.md:5)

一方、lockwaitの`s0/s1`は計算されても保存されず、結果に残るのは`no_change`と`changed_tables`です。再送JSONには試験SHA・関数md5、r11には関数md5がありません。対応表と時系列ログは補強になりますが、**X-19条件3の完全充足とは判定しません**。補完runで採取し、既存runへ未採取値を実測として後付けしないことが条件です。

本番適用時は、#1の`prod_apply`と同じ型で次を保存してください。

| 証拠 | 必須内容 |
|---|---|
| `00_precheck`・`01_before_ddl` | 直前9関数・依存helper・トリガーの定義とmd5、所有者・属性・本番ACL、復旧DDL。資料庫設定変更側の鍵813共用も照合。不一致なら中止。 |
| `01_rows_before` | 関連業務行・受付記録・同期rev・資料庫の主キー集合と全列ハッシュ。 |
| `02_applied`・`02_funcs_after`・`02_rows_after` | 承認SHAの9関数だけを1トランザクション適用。本文一致、属性・本番ACL不変、DDLによる行不変を確認。 |
| `03_userchk` | 承認された動作確認の応答と前後行差分。操作対象・対応受付・rev以外の変化がないこと。 |

無料試用開始前の残りは、最大5件に整理すると次のとおりです。

1. **試験の形式：** `member_reactivate`の同期rev待機中owner→office降格を、正常対照・修正前後・取消確認付きで補完する。
2. **試験の形式：** 比較ハッシュ本体、保持側の確定・失効状態、各runの試験SHA・9関数md5を保存し、旧説明との対応を明記する。
3. **製品の安全〔本番反映〕：** 本人の版固定承認後、当日照合・復旧DDL保存・9関数一括適用・前後採証・動作確認を完了する。
4. **試験の形式〔別枠〕：** #1の本人による一覧表示と前後行証拠を完了する。ACL差の説明追記は確認済み。
5. **試験の形式〔別枠〕：** #2(A)の権限状態付き前後runとStorage本番対応を、既存条件どおり閉じる。

次の作業は、Claude Codeによる手元の補完試験・採証です。今回、追加の製品SQL修正を必要とする新規確定不具合は検出していません。