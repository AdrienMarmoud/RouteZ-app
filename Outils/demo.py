"""Carnet inventé pour les captures automatiques (jamais inclus dans l'appli)."""
import json, math, sys, uuid
out = sys.argv[1]
REF = 978307200  # Date Swift : secondes depuis 2001
import time
now = time.time()-REF
rid = str(uuid.uuid4()).upper()
pts = [dict(lat=45.76+.05*math.sin(i/60)+i*1e-4, lon=4.83+i*3e-4+.02*math.cos(i/45), alt=200+80*math.sin(i/50), speed=60+30*math.sin(i/13), time=now-7200+i*5) for i in range(500)]
ride = lambda n, i, d: dict(id=i, name=n, start=now-d, end=now-d+2500, meters=48200, moving=2500, maxSpeed=90, maxLean=31)
old = str(uuid.uuid4()).upper()  # sortie d'avant la lecture de la moto
for i in (rid, old): json.dump(pts, open(f"{out}/trace-{i}.json", "w"))
fill = lambda km, l, d: dict(id=str(uuid.uuid4()).upper(), date=now-d*86400, km=km, liters=l, price=l*1.8, full=True)
serv = lambda t, km, d: dict(id=str(uuid.uuid4()).upper(), task=t, date=now-d*86400, km=km, cost=0, note="")
json.dump(dict(odometer=12650, rides=[ride("Exemple A", rid, 7200) | dict(bike=dict(maxRpm=8640, gears=[60, 90, 210, 380, 520, 640, 600], liters=2.6, litersKm=48.2, maxTemperature=98))]+[ride(f"Exemple {c}", old if c == "B" else str(uuid.uuid4()).upper(), 90000*k) for k, c in enumerate("BCD", 1)]
               + [ride(f"Exemple {m}-{n}", str(uuid.uuid4()).upper(), 86400*(30*m+5*n)) for m in range(1, 9) for n in range(1+m*3 % 5)],
               fills=[fill(12000-350*m, 17, 30+30*m) for m in range(8, 0, -1)]+[fill(12000, 13, 30), fill(12260, 13.4, 20), fill(12540, 14.6, 5)],
               services=[serv("lube", 11900, 40), serv("oil", 4000, 300), serv("slack", 12300, 20), serv("brake", 1000, 500)], riderNotes="", parkedLat=45.7612, parkedLon=4.8478), open(f"{out}/carnet.json", "w"))
