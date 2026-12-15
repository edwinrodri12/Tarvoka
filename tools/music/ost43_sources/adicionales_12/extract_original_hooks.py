import ast, json
from pathlib import Path
from catalog import add,TRACKS
ROOT=Path(__file__).parent
SOURCE=ROOT.parent/'facciones_v2/sources'
# Read only the score declarations, not the synthesis code or rendering loops.
profiles=[('norte','alianza_norte','Águila de acero',164,'jet','trumpet','horn strings flute bells'),('escarlata','pacto_escarlata','León desatado',150,'metal','trombone','trombone cello choir timpani'),('verde','union_verde','Raíces invencibles',144,'marchrock','oboe','oboe flute strings harp'),('solar','confederacion_solar','Corona solar',160,'jet','trumpet','fm trumpet bells strings'),('violeta','sindicato_violeta','Sobrecarga de titanio',168,'pulse','fm','fm synth cello marimba'),('ambar','legion_ambar','Furia del dragón',156,'metal','horn','trombone horn choir timpani'),('turquesa','dominio_turquesa','Tridente de tormenta',152,'marchrock','trumpet','trumpet flute strings bells'),('onix','orden_onix','Protocolo cero',160,'metal','fm','bass_clarinet sonar cello synth')]
for short,key,title,bpm,groove,alt,colors in profiles:
 src=(SOURCE/f'compose_{short}_v2.py').read_text();start=src.index('CH=');end=src.index('sections=',start);ns={};exec(compile(src[start:end],short,'exec'),ns)
 hook=ns.get('HOOK',ns.get('H'));counter=ns.get('COUNTER',ns.get('DRIVE',ns.get('T',hook))); assert len(hook)==8
 add(title,'poder_'+key,'Poder de comandante: '+key,bpm,4,60,'minor','0:m '*8,'0:m '*8,'0:4|0:4|0:4|0:4','0:4|0:4|0:4|0:4','a b solo ending',groove,'electric_lead',alt,colors,False)
 t=TRACKS[-1];t['exact']={'hook':hook,'counter':counter,'chords_a':[ns['CH'][k] for k in ns['A']], 'chords_b':[ns['CH'][k] for k in ns['B']]};t['tonic']=hook[0][0][1]%12+60
# Different original themes, not faction derivatives.
add('Más allá del límite','superpoder','Superpoder: metal sinfónico',174,4,64,'harmonic','0:m 5:M 3:m 4:7 0:m 1:d 5:M 4:7','5:M 2:M 3:m 4:7 0:m 3:m 4:7 0:m','0:1 0:1 2:1 4:1 7:2 6:2|5:2 4:1 6:1 8:2 7:2|9:1 8:1 7:2 6:1 4:1 5:2|6:2 4:2 3:1 1:1 0:2','7:2 9:1 11:1 13:2 11:2|10:2 9:1 8:1 7:4|6:1 7:1 9:2 11:2 8:2|7:3 6:1 4:2 0:2','a build solo ending','metal','electric_lead','trumpet','trombone choir strings horn timpani',False)
add('El último horizonte','jefe_final','Batalla final: confrontación decisiva',148,4,61,'harmonic','0:m 1:d 5:M 4:7 3:m 0:m 1:d 4:7','5:M 2:M 6:d 0:m 3:m 5:M 4:7 0:m','0:2 1:1 4:1 6:2 5:2|3:1 4:1 6:2 7:2 4:2|5:2 7:1 9:1 8:2 7:2|6:2 4:2 1:2 -1:2','5:3 7:1 9:2 11:2|10:2 8:1 7:1 6:2 4:2|3:1 5:1 7:1 9:1 11:2 12:2|11:2 9:2 6:2 0:2','a dark b build quiet a solo b dark build final final','metal','electric_lead','horn','choir trombone cello strings bells timpani')
add('Mesa de generales','seleccion_comandantes','Menú: selección de comandantes',116,4,65,'mixolydian','0:M 6:M 3:M 4:m 0:M 1:m 6:M 3:M','3:M7 0:M 5:m 6:M 1:m 3:M 4:m 0:M','0:1 2:1 4:2 6:1 5:1 4:2|3:2 5:1 4:1 2:2 1:2|0:2 3:1 5:1 7:2 5:2|4:2 3:1 1:1 0:4','4:2 6:1 7:1 9:2 8:2|7:2 5:1 4:1 2:4|3:1 5:1 6:2 7:2 4:2|3:2 1:2 0:4','intro a b quiet a b build final','command','clean_guitar','trumpet','marimba piano clarinet strings synth flute')
add('Meridian despierta','introduccion','Introducción cinematográfica',100,4,62,'dorian','0:m 3:M 2:M 4:m 0:m 5:d 6:M 4:7','2:M 3:M 0:m 5:M 3:m 2:M 4:7 0:m','0:3 2:1 4:2 3:2|1:2 3:1 5:1 4:4|2:2 4:2 7:1 6:1 4:2|3:3 1:1 0:4','4:2 6:1 7:1 9:2 7:2|6:2 4:2 3:2 2:2|5:1 7:1 9:2 11:2 9:2|7:3 4:1 2:2 0:2','intro quiet a b dark build final ending','anthem','cello','horn','piano harp strings trumpet choir bells',False)
(ROOT/'extended_catalog.json').write_text(json.dumps(TRACKS[-12:],ensure_ascii=False,indent=2))
