# ロック待ち中の失効 競合試験 pre-r7b（2026-12-05T12:57:04.570Z・run mxaf304f）
判定: pass=false  不合格=schedule_save, schedule_save (受付番号の鍵), schedule_save (記録済み結果の再送), pipeline_save (記録済み結果の再送), member_set_role (降格), site_library_rpc (降格・管理者限定文書の download), site_library_rpc (降格・prepare 既存ファイル), pipeline_save (関連現場の行待ち), member_reactivate (名簿行の待ち), member_set_name (別の値), pipeline_save (現場名で補う分岐), member_reactivate (office 対象・owner→office 降格), site_library_rpc (待ち中に資料庫を無効化), schedule_save (同期 rev 待ち中にセッション削除), pipeline_save (現場名分岐・待ち中に現場名変更＋inactive), pipeline_save (現場なし・担当者あり・担当者の行待ち中に inactive), member_set_role (同期 rev 待ち中に owner→office 降格・office 対象), member_set_name (他人・同期 rev 待ち中に owner→worker 降格), member_reactivate (同期 rev 待ち中に owner→office 降格・office 対象), schedule_delete, pipeline_save, pipeline_delete, member_set_role, member_set_name, member_reactivate, invite_revoke, site_library_rpc  待ち未観測=member_reactivate (名簿行の待ち), member_reactivate (office 対象・owner→office 降格)
restore の正常対照（削除済み文書・owner）: 200/ok(ok=true)
read_only 会社の正常対照: download=200/ok(ok=true) prepare=403/read_only(blocked=true)

| RPC | OK | 対照 | 鍵保持 | 待ち観測 | 待ち後に拒否 | 行不変 | 競合時の応答 | 変化した表 |
|---|---|---|---|---|---|---|---|---|
| schedule_save | **×** | 200/saved | true | true | false | false | 200/saved | schedule_requests/schedule_sync_rev/schedules |
| schedule_save (受付番号の鍵) | **×** | 200/saved | true | true | false | false | 200/saved | schedule_requests/schedule_sync_rev/schedules |
| schedule_save (記録済み結果の再送) | **×** | 200/saved | true | true | false | true | 200/saved | - |
| pipeline_save (記録済み結果の再送) | **×** | 200/saved | true | true | false | true | 200/saved | - |
| member_set_role (降格) | **×** | 200/ok | true | true | false | false | 200/ok | schedule_sync_rev/tenant_memberships |
| site_library_rpc (降格・管理者限定文書の download) | **×** | 200/ok | true | true | false | true | 200/ok | - |
| site_library_rpc (降格・prepare 既存ファイル) | **×** | 200/ok | true | true | false | true | 200/ok | - |
| pipeline_save (関連現場の行待ち) | **×** | 200/saved | true | true | false | false | 200/saved | site_pipeline_requests/site_pipeline |
| member_reactivate (名簿行の待ち) | **×** | 200/ok | true | false | false | true | 200/ok | - |
| member_set_name (別の値) | **×** | 200/ok | true | true | false | false | 200/ok | schedule_sync_rev/tenant_memberships |
| pipeline_save (現場名で補う分岐) | **×** | 200/saved | true | true | false | false | 200/saved | site_pipeline_requests/site_pipeline |
| member_reactivate (office 対象・owner→office 降格) | **×** | 200/ok | true | false | false | true | 200/ok | - |
| site_library_rpc (待ち中に資料庫を無効化) | **×** | 200/ok | true | true | false | false | 200/ok | site_documents/site_file_versions |
| schedule_save (同期 rev 待ち中にセッション削除) | **×** | 200/saved | true | true | false | false | 200/saved | schedule_requests/schedule_sync_rev/schedules |
| pipeline_save (現場名分岐・待ち中に現場名変更＋inactive) | **×** | 200/saved | true | true | false | false | 200/saved | site_pipeline_requests/site_pipeline |
| pipeline_save (現場なし・担当者あり・担当者の行待ち中に inactive) | **×** | 200/saved | true | true | false | false | 200/saved | site_pipeline_requests/site_pipeline |
| member_set_role (同期 rev 待ち中に owner→office 降格・office 対象) | **×** | 200/ok | true | true | false | false | 200/ok | schedule_sync_rev/tenant_memberships |
| member_set_name (他人・同期 rev 待ち中に owner→worker 降格) | **×** | 200/ok | true | true | false | false | 200/ok | schedule_sync_rev/tenant_memberships |
| member_reactivate (同期 rev 待ち中に owner→office 降格・office 対象) | **×** | 200/ok | true | true | false | false | 200/ok | schedule_sync_rev/tenant_memberships |
| schedule_delete | **×** | 200/deleted | true | true | false | false | 200/deleted | schedule_requests/schedule_sync_rev/schedules |
| pipeline_save | **×** | 200/saved | true | true | false | false | 200/saved | site_pipeline_requests/site_pipeline |
| pipeline_delete | **×** | 200/deleted | true | true | false | false | 200/deleted | site_pipeline_requests/site_pipeline |
| member_set_role | **×** | 200/ok | true | true | false | false | 200/ok | schedule_sync_rev/tenant_memberships |
| member_set_name | **×** | 200/ok | true | true | false | false | 200/ok | schedule_sync_rev |
| member_reactivate | **×** | 200/ok | true | true | false | false | 200/ok | schedule_sync_rev/tenant_memberships |
| invite_revoke | **×** | 200/ok | true | true | false | false | 200/ok | invites |
| site_library_rpc | **×** | 200/ok | true | true | false | false | 200/ok | site_documents/site_file_versions |