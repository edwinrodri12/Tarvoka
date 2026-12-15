# TARVOKA original score catalog. Notes are scale degrees (zero = tonic); : weights are rhythmic proportions per bar. x = rest.
# Harmony uses degree:quality (m minor, M major, d diminished, s suspended, 7 dominant, 5 power, m7/M7 seventh).
SCALES={'minor':[0,2,3,5,7,8,10],'major':[0,2,4,5,7,9,11],'dorian':[0,2,3,5,7,9,10],'phrygian':[0,1,3,5,7,8,10],'lydian':[0,2,4,6,7,9,11],'harmonic':[0,2,3,5,7,8,11],'mixolydian':[0,2,4,5,7,9,10]}
# each score: title, id, usage, tempo, meter, tonic, scale, progression A/B, themes A/B, sections (4 bars each), groove, lead A/B, colors, loop
TRACKS=[]
def add(title,id,use,bpm,meter,tonic,scale,ha,hb,a,b,sections,groove,lead,alt,colors,loop=True):
 TRACKS.append(dict(title=title,id=id,use=use,bpm=bpm,meter=meter,tonic=tonic,scale=scale,ha=ha.split(),hb=hb.split(),a=a.split('|'),b=b.split('|'),sections=sections.split(),groove=groove,lead=lead,alt=alt,colors=colors.split(),loop=loop))
add('Abismo hostil','abismo_hostil','Naval: submarinos, niebla marítima, emboscadas',104,5,59,'phrygian',
'0:m 1:M 5:M 4:5 0:m 2:M 1:M 4:7','5:M7 3:m 0:m 1:M 2:M 5:M 3:m 4:7',
'0:3 1:1 4:2 3:2 2:2|1:2 3:1 2:1 0:4 x:2|5:3 4:1 2:2 1:2 0:2|4:2 3:1 1:1 0:2 -1:2 x:2',
'5:4 7:2 6:1 5:3|3:2 4:2 5:4 3:2|2:3 1:1 0:2 4:4|3:2 2:2 1:2 -1:2 0:2',
'intro a a dark b quiet b build solo dark a final','stealth','bass_clarinet','electric_lead','cello sonar marimba horn choir')
add('Alas supersónicas','alas_supersonicas','Aéreo: intercepción y superioridad aérea',156,4,66,'minor',
'0:m 5:M 2:M 6:M 3:m 5:M 4:7 0:m','2:M 6:M 0:m 4:m 5:M 3:m 4:7 4:7',
'0:1 2:1 4:2 7:1 6:1 4:2|5:1 4:1 2:2 3:1 4:1 6:2|7:2 9:1 8:1 7:2 4:2|6:1 5:1 3:2 1:2 0:2',
'4:1 7:1 9:2 11:1 9:1 7:2|6:2 4:1 5:1 7:2 6:2|5:1 6:1 7:1 8:1 9:2 11:2|10:1 8:1 6:2 4:2 3:2',
'intro a a build b b quiet solo a dark b build a b final final','jet','electric_lead','trumpet','fm strings synth bassoon bells')
add('Cielo en llamas','cielo_en_llamas','Aéreo: ofensiva aérea, protección de corredores',132,4,62,'harmonic',
'0:m 3:m 5:M 4:7 0:m 2:M 1:d 4:7','5:M 2:M 3:m 0:m 1:d 5:M 4:7 0:m',
'0:2 4:1 3:1 7:2 6:2|5:3 4:1 3:2 1:2|2:1 3:1 5:2 8:2 7:2|6:2 4:2 3:1 1:1 0:2',
'7:3 9:1 8:2 6:2|5:2 7:2 4:3 x:1|3:1 4:1 5:2 6:2 8:2|7:2 6:1 4:1 1:2 0:2',
'intro a a b dark a quiet b build solo a b final final','metal','horn','electric_lead','trombone strings choir flute timpani')
add('Antes del primer disparo','antes_del_primer_disparo','Campaña I: Las primeras 72 horas (capítulos 1–10)',102,4,62,'dorian',
'0:m 3:M 2:M 4:m 0:m 5:d 6:M 4:m','2:M7 6:M 3:M 0:m 5:d 3:M 4:7 0:m',
'0:3 2:1 3:2 4:2|5:2 4:1 2:1 1:4|2:2 4:2 6:1 5:1 4:2|3:3 1:1 0:3 x:1',
'4:4 5:2 7:2|6:2 4:1 3:1 2:4|5:2 7:2 8:2 7:2|4:3 2:1 1:2 0:2',
'intro a a quiet b a dark b build b a final','march','oboe','horn','piano cello strings clarinet bells')
add('Fronteras en llamas','fronteras_en_llamas','Campaña II: Fronteras en llamas (capítulos 11–20)',126,4,57,'minor',
'0:m 6:M 5:M 4:7 0:m 3:m 2:M 4:7','5:M 3:m 0:m 6:M 2:M 3:m 4:7 4:7',
'0:2 0:1 2:1 4:2 3:2|6:2 5:2 4:1 3:1 2:2|5:2 7:1 6:1 5:2 2:2|4:3 3:1 1:2 -1:2',
'5:3 4:1 7:2 9:2|8:2 7:1 5:1 4:4|2:1 4:1 5:2 7:2 5:2|4:2 3:2 1:2 0:2',
'intro a a b dark a quiet b build solo b final final','marchrock','trombone','electric_lead','trumpet cello strings choir timpani')
add('El precio de la victoria','precio_de_la_victoria','Campaña III: La guerra que alimentamos (capítulos 21–30)',86,3,64,'minor',
'0:m 5:M7 2:M 6:M 3:m 0:m 5:M 4:7','2:M7 4:m 0:m 5:M 3:m 2:M 4:7 0:m',
'0:2 2:1 4:3|5:2 4:1 2:2 x:1|3:1 4:1 6:2 5:2|4:3 2:1 1:2',
'7:3 6:1 4:2|5:2 3:1 2:3|4:2 5:1 7:1 6:2|3:2 1:1 0:3',
'intro a quiet b a dark b a build b quiet final final final','waltz','cello','piano','oboe strings harp choir horn')
add('Expediente Nudo Siete','expediente_nudo_siete','Campaña IV: Expediente Nudo Siete (capítulos 31–40)',110,5,60,'harmonic',
'0:m 1:d 5:M 4:7 0:m 3:m 1:d 4:7','3:m 5:M 2:M 4:7 0:m 1:d 5:M 4:7',
'0:2 1:1 2:2 x:1 6:2 4:2|1:1 3:2 6:1 5:2 3:2 1:2|5:2 4:1 2:2 0:3 x:2|6:2 4:1 3:1 1:2 0:2 -1:2',
'3:3 5:1 7:2 6:2 3:2|5:2 7:1 8:1 9:2 7:2 5:2|2:2 4:2 6:1 5:1 4:2 2:2|1:2 3:1 4:1 6:2 4:2 0:2',
'intro a dark a quiet b dark build b solo a final','stealth','fm','cello','sonar bass_clarinet strings piano marimba')
add('El precio de la paz','precio_de_la_paz','Campaña V: cierre de Meridian (capítulos 41–50)',100,4,65,'major',
'0:M 4:M 5:m 3:M 1:m 5:m 3:M 4:7','5:m 3:M 0:M 4:M 1:m 3:M 4:7 0:M',
'0:2 2:1 4:1 5:2 4:2|3:2 2:1 1:1 4:4|5:2 7:1 9:1 8:2 7:2|6:3 4:1 3:2 2:2',
'5:3 7:1 9:2 11:2|10:2 9:2 7:3 x:1|8:2 7:1 5:1 4:2 6:2|7:4 4:2 0:2',
'intro a quiet a b build b dark quiet solo a b build b final final','anthem','horn','strings','piano cello trumpet choir harp')
add('Cuenta regresiva','cuenta_regresiva','Crítica: límite de turnos, presión creciente',140,4,61,'harmonic',
'0:m 1:d 0:m 4:7 5:M 3:m 1:d 4:7','3:m 5:M 1:d 4:7 0:m 5:M 4:7 4:7',
'0:1 0:1 2:1 1:1 4:2 3:2|1:1 3:1 6:2 5:1 3:1 1:2|0:1 2:1 4:1 3:1 6:2 5:2|4:1 3:1 1:1 0:1 -1:2 x:2',
'3:2 4:1 6:1 7:2 6:2|5:1 7:1 9:2 8:1 7:1 5:2|1:1 3:1 4:2 6:2 7:2|6:1 4:1 3:1 1:1 0:2 -1:2',
'intro a dark b a build b dark final final','pulse','fm','electric_lead','strings marimba synth trombone timpani')
add('Última línea','ultima_linea','Crítica: desventaja severa o amenaza a objetivo esencial',118,4,58,'minor',
'0:m 5:M 3:m 4:7 0:m 2:M 6:M 4:7','5:M 6:M 0:m 4:m 3:m 5:M 4:7 0:m',
'0:3 2:1 3:1 4:3|5:2 4:2 2:2 0:2|3:1 5:1 7:2 6:2 4:2|3:2 1:2 -1:2 0:2',
'5:4 7:2 9:2|8:3 7:1 6:2 4:2|3:2 4:2 5:1 7:1 6:2|4:2 3:1 1:1 0:4',
'intro a a dark quiet b build a solo b final final','marchrock','cello','electric_lead','trombone horn strings choir timpani')
add('Silencio de radar','silencio_de_radar','Crítica: operaciones encubiertas y alerta de inteligencia',108,4,63,'phrygian',
'0:m 1:M 0:m 6:m 5:M 1:M 3:m 4:7','5:M 2:M 1:M 0:m 3:m 5:M 1:M 4:7',
'0:1 x:1 1:1 4:1 2:2 x:2|1:2 3:1 2:1 0:2 -1:2|0:1 4:1 x:2 5:1 4:1 2:2|6:2 4:1 3:1 1:2 0:2',
'5:2 4:1 2:1 1:2 0:2|2:1 3:1 5:2 7:2 5:2|1:2 2:1 3:1 4:2 3:2|0:3 1:1 -1:2 x:2',
'intro a quiet dark b a dark b build a final final','stealth','bass_clarinet','fm','sonar marimba cello strings synth')
add('Sala de estrategia','sala_de_estrategia','Menú: centro de mando, planificación y selección',96,4,60,'mixolydian',
'0:M7 5:m7 3:M 4:m 0:M 1:m 6:M 3:M','3:M7 0:M 1:m7 5:m 6:M 3:M 4:m 0:M',
'0:2 2:1 4:1 6:2 5:2|5:2 4:1 2:1 1:2 x:2|3:1 4:1 6:2 7:2 5:2|4:3 2:1 1:2 0:2',
'3:2 5:2 7:1 8:1 7:2|6:2 4:2 2:3 x:1|1:2 3:1 5:1 7:2 6:2|5:2 3:1 2:1 0:4',
'intro a a quiet b a b quiet b build a final','command','marimba','clarinet','piano clean_guitar strings synth flute')
add('Mapas de Meridian','mapas_de_meridian','Menú: selección de misiones, mapas y comunidad',112,3,67,'lydian',
'0:M 1:M 4:M 5:m 0:M7 3:d 1:M 4:M','5:m 2:m 1:M 0:M 4:M 1:M 5:m 0:M',
'0:2 2:1 3:1 4:2|1:1 3:1 5:2 4:2|4:2 6:1 7:1 5:2|2:2 1:1 0:3',
'5:2 7:1 9:1 8:2|6:3 4:1 2:2|1:1 3:1 5:1 7:1 6:2|4:2 3:1 2:1 0:2',
'intro a a b quiet a b build solo a b final final final','waltz','flute','clean_guitar','harp piano clarinet strings bells')
add('La bandera permanece','la_bandera_permanece','Resultado: victoria y fanfarria de cierre',124,4,67,'major',
'0:M 3:M 4:M 0:M 5:m 3:M 4:7 0:M','3:M 1:m 4:7 0:M 3:M 4:7 0:M 0:M',
'0:1 2:1 4:2 7:4|5:2 3:1 4:1 6:2 7:2|4:1 5:1 6:2 9:2 8:2|7:4 4:2 0:2',
'7:2 9:1 11:1 10:2 9:2|8:2 7:2 6:2 4:2|6:1 7:1 9:2 11:2 9:2|14:4 11:2 7:2',
'intro a b ending','fanfare','trumpet','horn','strings trombone choir timpani bells',False)
add('Bajo el estandarte caído','estandarte_caido','Resultado: derrota y despedida',74,3,62,'minor',
'0:m 5:M 3:m 4:7 0:m 2:M 5:M 0:m','5:M 3:m 0:m 4:m 2:M 5:M 4:7 0:m',
'4:3 3:1 2:2|5:2 4:1 2:3|3:2 1:1 0:3|1:2 -1:1 0:3',
'5:3 7:1 4:2|3:2 2:1 0:3|2:2 4:1 3:1 1:2|0:4 x:2',
'intro a b ending','lament','cello','piano','oboe strings horn harp bells',False)
add('Más allá de Meridian','mas_alla_de_meridian','Créditos: epílogo, memoria y esperanza',92,4,62,'major',
'0:M 4:M 5:m 3:M 1:m 5:m 3:M 4:7','5:m 2:m 3:M 0:M 1:m 3:M 4:7 0:M',
'0:3 2:1 4:2 3:2|4:2 6:1 7:1 5:4|5:2 7:2 9:1 8:1 7:2|3:3 4:1 2:2 1:2',
'5:2 7:1 9:1 11:4|10:2 9:1 7:1 6:2 4:2|3:2 5:1 7:1 9:2 7:2|6:2 4:2 2:2 0:2',
'intro a a quiet b a build b quiet solo b build a b final final ending','anthem','piano','horn','cello strings harp flute trumpet choir',False)
