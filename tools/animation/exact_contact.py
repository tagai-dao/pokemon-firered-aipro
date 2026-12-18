"""Exact separating-axis test on sampled float32 vertex coordinates."""
from fractions import Fraction

def sub(a,b):
    return tuple(x-y for x,y in zip(a,b))
def dot(a,b):
    return sum(x*y for x,y in zip(a,b))
def cross(a,b):
    return tuple(a[i-2]*b[i-1]-a[i-1]*b[i-2] for i in range(3))
def check(a,b,scale):
    coords=[float(x).as_integer_ratio() for pt in [*a,*b] for x in pt]
    unit=max(q for p,q in coords)
    values=[p*(unit//q) for p,q in coords]
    x,y=([tuple(values[k:k+3]) for k in range(i,i+9,3)] for i in (0,9))
    def edges(t):return [sub(v,t[k-1]) for k,v in enumerate(t)]
    ex,ey=edges(x),edges(y)
    for e,t,o in [(ex,y,x),(ey,x,y)]:
        normal=cross(e[0],e[1])
        d=[dot(normal,sub(v,o[0])) for v in t]
        limit=dot(normal,normal)*(Fraction(float(scale))*unit/2000)**2
        if min(d)>=0 or max(d)<=0 or min(min(d)**2,max(d)**2)<=limit:return False
    for u in ex:
        for v in ey:
            axis=cross(u,v)
            if not any(axis):continue
            p=[dot(axis,w) for w in x]
            q=[dot(axis,w) for w in y]
            if max(p)<=min(q) or max(q)<=min(p):return False
    return True

def repeated(a):
    return any(all(a[i:i+3]) for i in range(len(a)-2))
