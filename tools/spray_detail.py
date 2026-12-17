"""Create an isolated detail variant from the same parametric spray source."""
from pathlib import Path

def detail(src, deep=False):
    def change(a,b):
        nonlocal src
        assert src.count(a)==1,a
        src=src.replace(a,b)
    change("(.430,-.103),(.425,-.101)", "(.436,-.103),(.435,-.101)")
    change("gold = material", "badge = material('Spray badge', '007887', .34)\ngold = material")
    change('spin(aqua, [(.145','spin(badge, [(.145')
    change('(.145,.032),(.147,.037),(.141,.045)', '(.154,.032),(.156,.037),(.151,.045)')
    change('slab(milk,[(-.218', '''def round_profile(points,passes):
    for _ in range(passes):
        points=[(a[0]*(1-t)+b[0]*t,a[1]*(1-t)+b[1]*t)
                for a,b in zip(points,points[1:]+points[:1]) for t in (.22,.78)]
    return points

slab(milk,round_profile([(-.218''')
    change('(-.123,.507)],\n     .233,.032,Matrix.Identity(4),4)', '(-.123,.507)],1),\n     .233,.014,Matrix.Identity(4),3)')
    change('slab(aqua,[(.156','slab(aqua,round_profile([(.156')
    change('(.192,.461)],.097,.016,Matrix.Identity(4),3)', '(.192,.461)],2),.097,.007,Matrix.Identity(4),3)')
    change("block(body,.275,.179,.055,.025,T((-.048,0,.693)),3)", "block(body,.237,.157,.049,.021,T((-.042,0,.693)),5)")
    if deep:
        # Replace the tall protruding side rail with a shallow inset gauge.
        change("T((0,-.439,-.234))", "T((0,-.434,-.247))")
        change("block(slate,.135,.043,.398,.021,side,3)", "block(badge,.116,.023,.246,.010,side,4)")
        change("for j in range(-2,3):", "for j in range(-1,2):")
        change("gold if j == 2 else milk,.082 if j%2==0 else .049,.012,.019,.004", "gold if j == 1 else milk,.073 if j==0 else .046,.006,.014,.002")
        change("T((0,-.024,j*.061))", "T((0,-.012,j*.064))")
        change("(.192,.461)],2)", "(.192,.461)],3)")
    return src

if __name__=='__main__':
    import sys
    s=detail(Path(__file__).with_name('refine_spray.py').read_text(), '--deep' in sys.argv)
    s=s.replace("ROOT = Path(__file__).resolve().parents[1]", "ROOT = Path(__file__).resolve().parent")
    s=s.replace("art/spray.blend","spray-detail.blend").replace("art/spray.png","spray-detail.png")
    Path('.tagclawgame/local/cycles18/detail.py').write_text(s.split('bpy.ops.render.render(')[0])
