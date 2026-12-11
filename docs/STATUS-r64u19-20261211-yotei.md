# STATUS: r64u19 系 自走検証の現在地（2026-12-11 11:1x JST・Mac/Claude Code・読むだけで作成）

> Mac の今をクラウド側と本人へ知らせる1枚。記録に無い事は書かない。食い違い（1行）: prompt_20261211_0937 の「u16→u15→u13 を出す」決まりは 1100 指示書で取り下げ済み。正は Mac の記録と進行中の自走検証。

## 1. 本番
- r63n のまま（dpl_Efs55HwgjrGqPXD2KAffFMyDSDVh・index.html 先頭12字 fe8e3385c6c7）。11:11 に live で確認。反映なし。

## 2. u13 より後の版（版名・採点・Codex 最後・扱い）
- u14〜u17: 中間版（u17-2 Codex 条件付き・差し戻し0）。出していない。
- u18c: 正式3社 88.77（ChatGPT94.63/Gemini88.89/Genspark82.80）。u18-2 条件付き・差し戻し0。未達・出さない。
- u19a(f19d): overall 91.60（ただし ChatGPT×1本人貼付＋Gemini×3＋Grok×3＝正規の3社×3回ではない）。Codex 1〜3回いずれも不合格 → 12-10 の本人承認後に取り下げ。出さない。
- u19b/h/i/j: Codex u19b-1・u19b-2 とも不合格（P2 残）。出す候補でない。
- u19N/u19M/u19NM3: 自走検証中。chain-u19NM3 封緘（seal 104・pack u19N fails=0）。まだ出していない・出す候補でない。

## 3. 自走検証を今動かしている物
- 別の Claude Code セッション 9208a93b（作業ディレクトリ Projects/kansei-code-web・Codex companion・約09:29 起動）。回帰テスト node tests/*.cjs が 11:11 稼働中。
- この yotei-audit セッションは二重にしない（新しい直し・採点・Codex 依頼・デプロイを足さない＝完了定義#5）。駆動が30分止まれば引き継ぐ。

## 4. 今の版（u19N 系）で残っている確かめ
- Codex 差し戻し0（合格/条件付き）: 未達。最新 Codex は u19b 系で不合格。
- 正式採点 3社×3回 平均≥90: u19N 系は未取得。
- 回帰: chain 封緘済だが既知の失敗群（r59f/r60a 等・決めた変更由来の数本）が残る＝要精査。
- 戻し先 r63n の正式点: 記録（r47-eval/scores）にクリーンな平均が無く不確実（手順4の +0.5 判定は要確認）。

## 5. 12-10 以降の各 AI 使用回数（記録から数えた範囲・版ごと上限内かは統括記録側で確認・内訳不確実）
- Codex（u15〜u19 の結果ファイル）11 件／3社採点（scores r64u15 以降のフォルダ）12 件／Grok 記録 2 件。

## 6. 本番反映（12-11 13:27・別会話 9208a93b が実行・この yotei-audit セッションが独立検証・追記 13:4x）
- 反映版: u19M（f19M・index 先頭12字 1e8c14af8cbb）。deploy dpl_27EyQ4h9MD4EhbLNZytyua6cUoaK（READY・production・alias yotei-tsukurunja-app）。本番は r63n→u19M に更新。
- 独立照合（live vs stage-r64）: 11 ファイル全一致（index/PACKAGE-MANIFEST/sw/ledger-ui/calc/bank/calendar-zoom/board-pipeline/ai-export/company-calendar/shared-login-entry）。feature-config.js 9af4307c8974（COMPANY_BIZ 無効のまま）。
- 本番試験: SW 3/3 PASS（CacheStorage tkr-app-r64-1e8c14af8cbb・65 件・index 有・オフライン帯表示）／ヘッダー ALL_R64_PROD_HDR 53/53。NG・DIFF 0。
- 条件: 正式採点 3 社平均 90.13（ChatGPT 90.70／Gemini 87.93／Genspark 91.77）≥90。Codex u19b-3 = u19M rev2 条件付き合格・新規差し戻し 0。
- 残る注意（不確実・駆動側/本人の確定待ち）: ① Codex の条件＝本人判断の例外（S07 重なり 1→2・D3 コントラストの引換え・狭幅 2 タップ）の公開前確定が未了。② Codex は本命 u19N を先に・u19M は別便を示唆したが、駆動側は u19M（u19N 含む）を反映。③ 採点パック r64u19Mtc と反映版 1e8c14af8cbb の対応は未独立確認。④ 承認書への「結果」節の push は駆動側がまだ（完了定義#2/#4）。
- 戻すコマンド（必要時・駆動側の責務・NG は未検出）: bash deploy-cand-r63.sh r63（→ r63n fe8e3385c6c7）。

## 7. 本人の実機確認（クラウド側の記録・2026-12-11）
- 本人（わたる）から、この会話で「実機確認しました。」と報告があった（原文のまま）。
- 対象は本番の u19M（dpl_27EyQ4h9MD4EhbLNZytyua6cUoaK・/shared/index.html 1e8c14af8cbb）。
- どの端末でどの画面を確かめたかは、報告に含まれていない（不確実）。
- 残り（節 6 の注意点）は変わらない：Codex の条件付き合格の例外 3 点の確定／承認書の「結果」の節の記入／採点パックと反映版の対応の確認／r63n の正式な点が記録に無い。
