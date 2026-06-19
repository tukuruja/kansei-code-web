# Docker Desktop を動かす手順（本人用・2026-11-19）

## 分かったこと
- 11-16 に Docker が止まった原因は **Mac のディスクが満杯**（Docker の記録に「no space left on device」）。設定の壊れではない。
- AI の shell から Docker を起動すると、Docker の設定フォルダ（Library/Group Containers）に触れない制限があり、「設定を読めない」エラー画面になる。**Docker は本人が Launchpad（または Finder のアプリケーション）から起動する**必要がある。
- 11-19 23:00 時点: AI が Docker の全プロセスを止め、空きは **11GB**。Docker の仮想ディスク（Docker.raw）は実サイズ 10GB。

## 手順（5 分）
1. 画面に Docker のエラー画面が残っていたら **「Quit」** を押す（「Reset to factory defaults」は押さない。手元の試験 DB が消える）。
2. 空き容量を確認: りんごメニュー → このMacについて → ストレージ。**15GB 以上**あるのが望ましい。足りなければ下の「空ける候補」。
3. Launchpad → **Docker** をクリック。メニューバーのクジラが止まる（白）まで 1〜2 分待つ。
4. エラー画面が出たら、その文面を写真に撮って AI へ。出なければ「001 続き」と送る（AI が試験環境を立ち上げて実行試験→Codex 受入まで進める）。

## 空ける候補（本人が消すか決める・AI は消さない）
| 場所 | 大きさ | 消して困るか |
|---|---|---|
| ~/Library/Caches（swiftpm・manus・genclaw・cursor の更新キャッシュ） | 約 5GB | 困らない（再生成される） |
| ~/.gradle（Android ビルドのキャッシュ） | 約 2GB | 次の Android ビルドが遅くなるだけ |
| ~/.cache | 約 2GB | 困らない |
| ~/yotei-web-remaining-20261023 ほか旧作業フォルダ（各 1〜2GB、約 50 個） | 合計 十数 GB | 公開済み・記録済みの版は消せる。消す前に AI に「どれが不要か」を一覧にさせる |
| ~/Library/Developer/Xcode/DerivedData | 約 1GB | 困らない（再ビルドで戻る） |

## 直らない時
- 「Reset to factory defaults」は最後の手段。手元の試験 DB（yotei-local-trial）は seed から作り直せるので失うものは少ないが、作り直しに 30 分かかる。押す前に AI へ一言。
- それでも駄目なら Docker Desktop の再インストール（https://docs.docker.com/desktop/setup/install/mac-install/ ・Apple シリコン版）。
