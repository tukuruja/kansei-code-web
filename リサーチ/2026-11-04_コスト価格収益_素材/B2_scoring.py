# B2 機能別採点の更新計算（標準ライブラリのみ・外部通信なし）
# 入力: 前回 06 の採点表（40行）を貼り付け済みの数値から読む。前回表は 06_機能別100点採点と有料の価値.md の「2. 機能別100点採点表」。
import re, json, sys, os
PREV = "/Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-03_事業評価_素材/06_機能別100点採点と有料の価値.md"
W = dict(U=20, V=15, A=20, O=10, M=10, I=5, S=10, R=10)
rows = {}
for line in open(PREV, encoding="utf-8"):
    m = re.match(r"\|\s*(F\d\d|X\d\d)\s*\|(.*)\|\s*$", line)
    if not m: continue
    c = [x.strip() for x in line.strip().strip("|").split("|")]
    if len(c) < 16: continue
    try:
        rid, name, imp = c[0], c[1], int(c[2])
        U, V, A, O, M, I, S, R = [int(x) for x in c[3:11]]
        comp = float(c[14]) if re.match(r"^[\d.]+$", c[14]) else float(c[13])
    except Exception:
        continue
    rows[rid] = dict(name=name, imp=imp, U=U, V=V, A=A, O=O, M=M, I=I, S=S, R=R, comp=comp)
assert len(rows) == 40, len(rows)

def total(r): return sum(r[k]*W[k] for k in W)/100.0
def fonly(r): return sum(r[k]*W[k] for k in "UVAOMI")/80.0
def stats(ids, rs):
    n = len(ids); imp = sum(rs[i]["imp"] for i in ids)
    return dict(n=n,
        avg_total=round(sum(total(rs[i]) for i in ids)/n,1),
        wavg_total=round(sum(total(rs[i])*rs[i]["imp"] for i in ids)/imp,1),
        avg_fonly=round(sum(fonly(rs[i]) for i in ids)/n,1),
        wavg_fonly=round(sum(fonly(rs[i])*rs[i]["imp"] for i in ids)/imp,1),
        avg_comp=round(sum(rs[i]["comp"] for i in ids)/n,1))

prev_stats = stats(list(rows), rows)

# ---- 更新（理由は B2 本文 3章に同じ文言で記載）----
upd = {}
def ch(rid, why, **kw):
    upd[rid] = dict(why=why, **kw)
new = {k: dict(v) for k, v in rows.items()}
def apply(rid, why, **kw):
    for k, v in kw.items(): new[rid][k] = v
    upd[rid] = dict(why=why, **kw)

apply("F01","予定カードに日報提出済み/未提出の印が付き、予定表だけで抜けが見える(コード読み。11/2のカードで✅/⚠️を閲覧確認した記録あり)。ただし1カードの情報量はさらに増えた", U=50, V=33)
apply("F09","初期値が開始8:00・終了17:00・休憩60分で入る(新しい日報のみ)。作業員5欄の入力手数が減る。全員一括・出来高検査・写真は未解決", U=48)
apply("F11","住所から距離・高速・燃料が新しい日報に自動入力される(Web・同意が前提・作業員作成の日報は距離のみ)。ただし出発地が自社住所の固定値、燃料185円/L・燃費8km/L・1台が既定値で、他社では誤った自動値になる", U=60, A=35, O=20)
apply("F12","会社の日報が履歴に出ない不具合は修正・自動試験済み(6本のうち3本が今回分)。ただし再発防止の実データ通し・実機は未確認", A=55)
apply("F16","単価未設定のマスタが赤字・最後の群で選べる(誤った0円計算の予防)。材料・機械・外注のCSV一括追加はあり。現場・作業員のCSVは無い。prompt方式は残る", U=40, A=52, O=35)
apply("F23","検証者の指摘(自動試験のみで実データ・提出検証なし)を採用して正確・信頼を下げる。会社共有OFFは変わらず", A=62)

# 新規行
new["F35"] = dict(name="予定カードの日報状態(提出済み/未提出・日印)", imp=2, U=60, V=55, A=55, O=40, M=45, I=20, S=8, R=10, comp=60.0)
upd["F35"] = dict(why="新規。11/3に本番反映。現場・日付・予定IDで突合し、読めていない月は何も言わず、会社の一般の人には出さない設計。競合の同種機能の有無は公式ページ未確認のため、競合点は暫定60(低確度)", **{k:new["F35"][k] for k in "UVAOMISR"})

# 検証者指摘: リンク(F24)とOFF(F31)は機能として数えず別掲
EXCL = ["F24","F31"]
ids_all = list(new)
ids_feat = [i for i in ids_all if i not in EXCL]
ids_feat_noX = [i for i in ids_feat if i.startswith("F")]
core = [i for i in ids_feat if new[i]["imp"]==3]
res = dict(
  prev_40=prev_stats,
  new_41_all=stats(ids_all,new),
  new_39_excl_link_and_off=stats(ids_feat,new),
  new_functions_only_F=stats(ids_feat_noX,new),
  core_imp3=stats(core,new),
  core_ids=core,
  updated_rows=upd,
  axis_avg_39={k: round(sum(new[i][k] for i in ids_feat)/len(ids_feat),1) for k in "UVAOMISR"},
)
# 前回40行との再現チェック
assert abs(prev_stats["avg_total"]-30.9) < 0.15, prev_stats
rows_out = []
for i in ids_all:
    r = new[i]; rows_out.append(dict(id=i, name=r["name"], imp=r["imp"], total=round(total(r),1), fonly=round(fonly(r),1),
        prev_total=round(total(rows[i]),1) if i in rows else None, comp=r["comp"], excluded=(i in EXCL)))
res["rows"] = rows_out
json.dump(res, open(os.path.join(os.path.dirname(os.path.abspath(__file__)),"B2_scoring_result.json"),"w",encoding="utf-8"), ensure_ascii=False, indent=1)
print(json.dumps({k:res[k] for k in ["prev_40","new_41_all","new_39_excl_link_and_off","new_functions_only_F","core_imp3","axis_avg_39"]}, ensure_ascii=False, indent=1))
for r in rows_out:
    if r["prev_total"] is None or abs(r["total"]-r["prev_total"])>0.05: print(r)
