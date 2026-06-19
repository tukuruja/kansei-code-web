# ロック待ち中の失効 競合試験 debug-r7（2026-12-05T12:43:35.834Z・run mxaelo2p）
判定: pass=true  不合格=なし  待ち未観測=なし
restore の正常対照（削除済み文書・owner）: 200/ok(ok=true)
read_only 会社の正常対照: download=200/ok(ok=true) prepare=403/read_only(blocked=true)

| RPC | OK | 対照 | 鍵保持 | 待ち観測 | 待ち後に拒否 | 行不変 | 競合時の応答 | 変化した表 |
|---|---|---|---|---|---|---|---|---|
| pipeline_save (現場なし・担当者あり・担当者の行待ち中に inactive) | ○ | 200/saved | true | true | true | true | 403/forbidden | - |