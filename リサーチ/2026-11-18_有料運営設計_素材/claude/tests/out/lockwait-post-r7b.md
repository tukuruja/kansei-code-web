# ロック待ち中の失効 競合試験 post-r7b（2026-12-05T12:58:04.616Z・run mxaf4agj）
判定: pass=true  不合格=なし  待ち未観測=なし
restore の正常対照（削除済み文書・owner）: 200/ok(ok=true)
read_only 会社の正常対照: download=200/ok(ok=true) prepare=403/read_only(blocked=true)

| RPC | OK | 対照 | 鍵保持 | 待ち観測 | 待ち後に拒否 | 行不変 | 競合時の応答 | 変化した表 |
|---|---|---|---|---|---|---|---|---|
| schedule_save | ○ | 200/saved | true | true | true | true | 200/forbidden | - |
| schedule_save (受付番号の鍵) | ○ | 200/saved | true | true | true | true | 200/forbidden | - |
| schedule_save (記録済み結果の再送) | ○ | 200/saved | true | true | true | true | 200/forbidden | - |
| pipeline_save (記録済み結果の再送) | ○ | 200/saved | true | true | true | true | 200/forbidden | - |
| member_set_role (降格) | ○ | 200/ok | true | true | true | true | 200/forbidden | - |
| site_library_rpc (降格・管理者限定文書の download) | ○ | 200/ok | true | true | true | true | 403/forbidden | - |
| site_library_rpc (降格・prepare 既存ファイル) | ○ | 200/ok | true | true | true | true | 403/forbidden | - |
| pipeline_save (関連現場の行待ち) | ○ | 200/saved | true | true | true | true | 200/forbidden | - |
| member_reactivate (名簿行の待ち) | ○ | 200/ok | true | true | true | true | 200/forbidden | - |
| member_set_name (別の値) | ○ | 200/ok | true | true | true | true | 200/forbidden | - |
| pipeline_save (現場名で補う分岐) | ○ | 200/saved | true | true | true | true | 200/forbidden | - |
| member_reactivate (office 対象・owner→office 降格) | ○ | 200/ok | true | true | true | true | 200/forbidden(owner_only) | - |
| site_library_rpc (待ち中に資料庫を無効化) | ○ | 200/ok | true | true | true | true | 403/library_disabled | - |
| schedule_save (同期 rev 待ち中にセッション削除) | ○ | 200/saved | true | true | true | true | 403/forbidden | - |
| pipeline_save (現場名分岐・待ち中に現場名変更＋inactive) | ○ | 200/saved | true | true | true | true | 200/forbidden | - |
| pipeline_save (現場なし・担当者あり・担当者の行待ち中に inactive) | ○ | 200/saved | true | true | true | true | 403/forbidden | - |
| member_set_role (同期 rev 待ち中に owner→office 降格・office 対象) | ○ | 200/ok | true | true | true | true | 403/forbidden | - |
| member_set_name (他人・同期 rev 待ち中に owner→worker 降格) | ○ | 200/ok | true | true | true | true | 403/forbidden | - |
| member_reactivate (同期 rev 待ち中に owner→office 降格・office 対象) | ○ | 200/ok | true | true | true | true | 403/forbidden | - |
| schedule_delete | ○ | 200/deleted | true | true | true | true | 200/forbidden | - |
| pipeline_save | ○ | 200/saved | true | true | true | true | 200/forbidden | - |
| pipeline_delete | ○ | 200/deleted | true | true | true | true | 200/forbidden | - |
| member_set_role | ○ | 200/ok | true | true | true | true | 200/forbidden | - |
| member_set_name | ○ | 200/ok | true | true | true | true | 200/forbidden | - |
| member_reactivate | ○ | 200/ok | true | true | true | true | 200/forbidden | - |
| invite_revoke | ○ | 200/ok | true | true | true | true | 200/forbidden | - |
| site_library_rpc | ○ | 200/ok | true | true | true | true | 403/forbidden | - |