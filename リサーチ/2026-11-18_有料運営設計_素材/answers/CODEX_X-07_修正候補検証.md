**候補 #1：条件付き。越境UPDATEは静的に遮断できる。ただし「自社の挙動不変」という説明は修正が必要。**  
**候補 #2：不合格。19表のREVOKE本体は妥当だが、default ACL・未確認のinvoker・戻し方に不足がある。**

YOTEI-OPS-20261118／X-07。指定資料と前回指摘を照合しました。**製品編集・DB接続・SQL実行は行っていません。**

**1．候補 #1：遮断できる範囲と挙動の変化**

[候補 #1](/Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/fix-candidates/01_receipt_expire_guard.sql:12)は、元の2関数と比較し、署名・`SECURITY DEFINER`・`search_path`を維持して、UPDATE条件だけに`public.is_member(p_tenant)`を追加しています。

Aだけに所属する本人が`p_tenant=B`を渡した場合、`is_member(B)=false`となり、Bの更新は0行です。**X-06の越境更新経路は閉じます。** 本人がBにも有効に所属している場合は、Bへの操作が許される設計です。

ただし、[実際のis_member](/Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/rpc_helpers_prod_20261118.sql:305)は次の条件を持ちます。

`session_alive ∧ 本人のactive所属 ∧ 会社active/read_only ∧ owner/officeならsession_verified`

候補コメントの「本人×所属×activeだけ」は不正確です。

| 自社呼出しの状態 | 修正後のexpire | 後続gate |
|---|---|---|
| 正常にgateを通過できる状態 | 従来どおり | 通過 |
| 会社がread_only、所属active、セッション有効 | **従来どおり更新する** | `forbidden` |
| `auth.sessions`行削除／pilot24期限切れ | **更新しなくなる** | `forbidden` |
| 通常セッションの30日／not_after超過だけで、session行は残存 | **従来どおり更新する** | `session_expired` |
| 所属停止／会社停止／owner・office未検証 | **更新しなくなる** | `forbidden` |
| is_member成立、会社共有・領収書同意が未済 | 従来どおり更新する | 同意条件で拒否 |

`can_write_business=true`なら`is_member=true`も成立するため、**正常な自社呼出しは不変**です。変わるのは、従来拒否されていた自社呼出しの先行更新の一部です。通常の30日・not_afterは`session_alive()`ではなく、[gate_base](/Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/rpc_helpers_prod_20261118.sql:80)が追加判定しています。

`SECURITY DEFINER`は表アクセスの実行権限を所有者へ切り替えます。標準Supabaseの`auth.uid()`が読むJWT本人は保持されます。`public.`／`auth.`の修飾も`search_path=''`と整合します。ただし、**対象DBの`auth.uid()`・`auth.jwt()`実定義は指定資料に含まれず、不確実**なので、適用前証拠に含めます。

呼出元は次の4箇所で、追補50本に追加の呼出しはありません。

| RPC | 呼出し |
|---|---|
| `receipt_list` | `expire(p_tenant)`：1623行 |
| `receipt_reserve` | `expire(p_tenant)`：1673行 |
| `receipt_upload_target` | `expire_one(p_tenant,p_receipt)`：1760行 |
| `receipt_withdraw` | `expire_one(p_tenant,coalesce(q.receipt_id,p_receipt))`：1804行 |

`p_tenant=A・p_receipt=Bの領収書ID`では、会社＋ID条件が一致せず、Bの更新は0行です。gateを通過した`upload_target`／新規requestの`withdraw`は`not_found`になります。既存request経由も会社条件で束縛されます。

なお、**同社の他人の期限切れ領収書を更新してから、本人条件で`not_found`になる既存挙動は残ります。**

**2．gateを先へ移す代替案との比較**

[gate／gate_base本文](/Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/rpc_helpers_prod_20261118.sql:62)に、`app_receipts`・`pending_upload`参照はありません。候補10行の「gateがpendingを見る恐れ」は、現在の本文では不採用理由になりません。

| 方法 | 利点 | 変化・注意 |
|---|---|---|
| helper内のis_memberガード | 2関数へ防御を集中でき、helper単体にも会社境界が効く | read_only・同意未済・通常期限切れなどの先行更新は残る |
| RPCでgateを先行 | gate拒否時のexpireも止められる | 4 RPCの変更が必要で、拒否時の既存挙動が広く変わる |

順序変更を採るなら、`lock_ctx → gate → expire → gate再確認`が妥当です。expire自体で待つ可能性があるため、後段の再確認は残します。

ただし、**後段gateの通常の`RETURN forbidden`では、既実行のexpireは取り消されません。** `receipt_reserve`の例外処理も挿入ブロックだけを戻し、その外側のexpireには及びません。今回の修正は「全拒否応答で更新ゼロ」を保証するものではありません。

**3．候補 #2：確認できた部分と不合格理由**

[19表の列挙](/Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/fix-candidates/02_revoke_legacy_tables.sql:13)は、q3の対象6権限の和集合と**完全一致**しました。

| 権限 | q3の件数 | 注意 |
|---|---:|---|
| INSERT／DELETE | 各18 | `site_pipeline`には元から無い |
| UPDATE | 17 | `invites`・`site_pipeline`には元から無い |
| TRUNCATE／REFERENCES／TRIGGER | 各19 | 列挙と一致 |
| SELECT | 17を維持 | policy19本とGRANT17表は別の数 |

影響の静的評価は次のとおりです。

- **既存definer RPC：** 所有者・所有者権限を変更しない通常構成では影響しません。ただし、所有者がauthenticatedの権限に依存する特殊構成は未証明で、`proowner`と実効権限の採取が必要です。
- **invoker 7本：** 5本は本文確認済みで、対象表への書込はありません。**`site_pipeline_site_status(text)`・`site_pipeline_text_key(text)`の2本は、指定SQLに定義がなく未確認**です。「7本すべて無影響」はまだ成立しません。
- **トリガ・FK：** REVOKEは登録済みトリガ・FKを削除しません。通常の即時invokerトリガは外側definer RPCの実行権限を引き継ぎます。同期更新の`touch → bump`もdefinerです。遅延トリガの有無は定義とDB版を追加確認します。
- **PostgREST SELECT：** SELECT権限とpolicyを変更しません。ただしpolicyがあるだけでSELECT権限は生まれません。
- **Realtime／Storage：** 補助証拠ではRealtime publication対象0表、Storage policy0・private bucket2です。今回のSQLはpublication、storage schema、既存service_role権限を変更しません。

また、**TRUNCATE／REFERENCESはRLSの対象外**です。「直接書込はすべてRLSで拒否済み」という説明は広すぎます。[PostgreSQL RLS仕様](https://www.postgresql.org/docs/17/ddl-rowsecurity.html)

不合格理由は次の4点です。

1. **default ACLの対象証拠が不足。** q2採取SQLは`defaclrole`とglobal設定を取得していません。`FOR ROLE postgres`が選ぶのは将来の作成者ロールです。`/supabase_admin`は別系統が残ることと整合しますが、作成者を直接確認する必要があります。「supabase_admin本人しか変更できない」は誤りで、対象ロールの権限を持つ実行者も変更できます。
2. **新規関数のPUBLIC EXECUTEを保証できない。** global／初期既定のPUBLIC EXECUTEがあれば、今回の`IN SCHEMA public ... FROM anon, authenticated`では消えません。schema別REVOKEでglobal付与を打ち消すこともできません。[ALTER DEFAULT PRIVILEGES仕様](https://www.postgresql.org/docs/17/sql-alterdefaultprivileges.html)
3. **「SELECT17だけ」は実効権限の証明にならない。** q3の`role_table_grants`はPUBLIC経由を除外し、MAINTAINも列挙しません。q2には`m`が見えるため、実表での残存は**不確実**です。raw ACLと`has_*_privilege`で確認します。[role_table_grants仕様](https://www.postgresql.org/docs/17/infoschema-role-table-grants.html)
4. **戻し方が過剰付与。** 候補33行どおり19表すべてへINSERT／UPDATE／DELETEを戻すと、`site_pipeline`へ元に無い3権限、`invites`へ元に無いUPDATEを増やします。default ACLも戻らず、正確な復旧になりません。

**4．適用順・戻し方・証拠SQL**

適用・復旧手順は各候補4行です。以下のSQLは**採取案であり未実行**です。

**#1**

1. #1を先に扱い、説明訂正後、2関数を同一トランザクションで適用する。
2. 下記SQLを適用前・適用後・各試験前後に採取する。
3. 復旧は保存した元の2関数DDLを同一トランザクションで再適用し、所有者・ACLも照合する。
4. 関数を戻しても更新済み行は戻らないため、データ復旧は前後証拠で対象を限定する。

```sql
SELECT p.oid::regprocedure AS fn,p.proowner::regrole AS owner,p.prosecdef,p.proconfig,p.proacl,pg_get_functiondef(p.oid) AS ddl FROM pg_proc p WHERE (p.pronamespace='public'::regnamespace AND p.proname IN ('app_receipt_expire','app_receipt_expire_one','is_member','app_receipt_gate','app_receipt_gate_base','session_alive','session_verified','app_session_within_life')) OR (p.pronamespace='auth'::regnamespace AND p.proname IN ('uid','jwt')) ORDER BY 1;
SELECT tenant_id,id,submitted_by,status,fail_reason,expires_at,updated_at FROM public.app_receipts ORDER BY tenant_id,id;
SELECT tenant_id,request_id,user_id,op,receipt_id,payload_hash,result_kind FROM public.app_receipt_requests ORDER BY tenant_id,request_id;
```

**#2**

1. #1の受入後、既存19表のREVOKEを独立して扱い、default ACL部分は証拠補完・再検証まで分離する。
2. 下記SQLを前後採取し、実効権限・SELECT・関数ACL・トリガ・policyの差分を確認する。
3. 失敗時はROLLBACK、commit後は保存ACLから元の表×権限・grantor・grant option・列権限だけを復元する。
4. default ACLの復旧は将来作成物にだけ効くため、変更期間中に作ったオブジェクトは個別照合する。

```sql
SELECT c.oid::regclass AS tbl,c.relowner::regrole AS owner,c.relacl,c.relrowsecurity,c.relforcerowsecurity,(SELECT jsonb_object_agg(a.attname,a.attacl::text) FROM pg_attribute a WHERE a.attrelid=c.oid AND a.attnum>0 AND NOT a.attisdropped AND a.attacl IS NOT NULL) AS column_acl FROM pg_class c WHERE c.relnamespace='public'::regnamespace AND c.relkind IN ('r','p') ORDER BY 1;
SELECT d.defaclrole::regrole AS creator,coalesce(n.nspname,'GLOBAL') AS scope,d.defaclobjtype,d.defaclacl FROM pg_default_acl d LEFT JOIN pg_namespace n ON n.oid=d.defaclnamespace WHERE d.defaclnamespace=0 OR n.nspname='public' ORDER BY 1,2,3;
SELECT c.oid::regclass AS tbl,r.role,x.privilege_type,has_table_privilege(r.role,c.oid,x.privilege_type) AS effective,has_any_column_privilege(r.role,c.oid,'INSERT,UPDATE,REFERENCES') AS any_column_write FROM pg_class c CROSS JOIN (VALUES ('anon'),('authenticated'),('service_role')) r(role) CROSS JOIN LATERAL (SELECT DISTINCT privilege_type FROM aclexplode(acldefault('r',c.relowner))) x WHERE c.relnamespace='public'::regnamespace AND c.relkind IN ('r','p') ORDER BY 1,2,3;
SELECT p.oid::regprocedure AS fn,p.proowner::regrole AS owner,p.prosecdef,p.proacl,p.proconfig,CASE WHEN p.proname IN ('site_pipeline_site_status','site_pipeline_text_key') THEN pg_get_functiondef(p.oid) END AS missing_definition FROM pg_proc p WHERE p.pronamespace='public'::regnamespace ORDER BY 1;
SELECT 'policy' AS kind,to_jsonb(p) AS evidence FROM pg_policies p WHERE p.schemaname IN ('public','storage') UNION ALL SELECT 'trigger',jsonb_build_object('table',t.tgrelid::regclass,'enabled',t.tgenabled,'ddl',pg_get_triggerdef(t.oid)) FROM pg_trigger t JOIN pg_class c ON c.oid=t.tgrelid WHERE NOT t.tgisinternal AND c.relnamespace='public'::regnamespace UNION ALL SELECT 'publication',to_jsonb(p) FROM pg_publication_tables p;
```

**5．Docker復旧後の手元試験**

A・Bは別会社、JWT=Aは「本人がAだけに所属」の意味です。正常対照は必要な本人検証・同意・有効payloadを用意し、各RPCの前に試験用行を初期状態へ戻します。

**#1：最大6件**

| # | JWTの会社／p_tenant | 操作・期待結果 | 確認する行 |
|---|---|---|---|
| 1 | A／B | 4 RPCすべて`forbidden` | Bの期限切れpendingを含むA/B行・requestが不変 |
| 2 | B・正常／B | listで期限切れをfailed化、reserve再送は`request_closed`、targetは`failed`、withdrawは`withdrawn` | expired行、未期限pending、request。**withdraw最終状態はcanceled** |
| 3 | A・正常／A、領収書IDはB | target／新規requestのwithdrawは`not_found` | B領収書不変、request不増 |
| 4 | A・read_only会社／A | listは`forbidden`だがexpireは動く | A期限切れ行だけfailed、未期限行不変 |
| 5 | A・session行削除／A | listは`forbidden`、expire停止 | A期限切れ行がpendingのまま |
| 6 | A・通常session行あり、not_after超過／A | listは`forbidden`・reason=`session_expired`だがexpireは動く | A期限切れ行がfailed、session行と未期限行不変 |

**#2：最大6件**

| # | JWTの会社／p_tenant | 操作・期待結果 | 確認する行 |
|---|---|---|---|
| 1 | A・正常owner／A | 有効payloadのschedule_save・master_saveが従来どおり成功 | A対象行・request・同期rev、B不変 |
| 2 | A／B | 同RPCが`forbidden`、更新なし | A/B対象行・request・同期revが不変 |
| 3 | A／直接RESTのため引数なし、対象会社A/B | 19表の直接INSERT／PATCH／DELETEが権限`42501` | 対象行不変、対象6権限の実効値false |
| 4 | A／直接SELECTの会社filter A/B | 明示SELECT17表で従来のpolicy結果を維持 | 許可されたA行だけ。invites・membershipsも前後比較 |
| 5 | A／A | 既存同期・手元Storage経路が従来どおり。Realtime設定不変 | 同期rev、object・bucket ACL、publication対象0を維持 |
| 6 | JWTなし／引数なし、DDL作成者別 | 試験table・sequence・functionを作成し、anon/authの実効権限をPUBLIC経由込みで判定 | 試験物ACL・default ACL。postgresと他作成者を区別し、試験後ROLLBACK |

次に必要なのは、**#1の説明訂正、#2の既存表REVOKEとdefault ACLの分離、欠落2関数の本文、正確な復旧手順**です。これらを静的に再検証した後、上記の手元実行受入へ進めます。