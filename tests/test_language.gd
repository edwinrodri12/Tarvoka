extends SceneTree
# The language layer: what it finds, what it leaves alone, and that the texts
# of the game stay in Spanish underneath.
const Language = preload("res://scripts/lang/Language.gd")
const Words = preload("res://scripts/lang/Words.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	_go.call_deferred()

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ",what)

func _say(words: Translation, text: String, wanted: String) -> void:
	var got: String = words.say(text)
	_check(got == wanted,"%s -> %s, se esperaba %s" % [text,got,wanted])

func _go() -> void:
	var words: Translation = Words.new()
	words.learn({"Hola":"Hello","Tanque":"Tank","Ronda %d":"Round %d","%s ataca a %s":"%s attacks %s",
		"Uno. Dos %d":"One. Two %d","relieve, agua":"relief, water","Sin dinero.":"No money.","%d casilla%s":"%d tile%s","%d de %s":"{2}: {1}","Vida %d%%":"Health %d%%","%s %d":"%s %d","Ronda %d de %d":"Round %d of %d","(listo)":"(ready)"})
	_say(words,"Hola","Hello")
	_say(words,"HOLA","HELLO")
	_say(words,"Ronda 12","Round 12")
	_say(words,"Ronda 3 de 9","Round 3 of 9")
	_say(words,"Tanque ataca a Dron X","Tank attacks Dron X")
	_say(words,"7 de Tanque","Tank: 7")
	_say(words,"Vida 40%","Health 40%")
	_say(words,"Hola · Ronda 2","Hello · Round 2")
	_say(words,"  Hola\nTanque","  Hello\nTank")
	_say(words,"(listo)","(ready)")
	_say(words,"Tanque · Uno. Dos 7\nHola","Tank · One. Two 7\nHello")
	_say(words,"Hola · relieve, agua","Hello · relief, water")
	_say(words,"✓ Tanque (listo)","✓ Tank (ready)")
	_say(words,"Hola: sin dinero","Hello: no money")
	_say(words,"Sin dinero. Hola","No money. Hello")
	_say(words,"4 casillas","4 tiles")
	_say(words,"tanque","tank")
	_say(words,"Algo sin traducir","Algo sin traducir")
	_say(words,"12 / 40","12 / 40")
	# A text written to be joined to another one is found beside it.
	words = Words.new()
	words.learn({"Hola":"Hello","Nivel %s":"Level %s","Nivel máximo · ":"Maximum level · "," · RONDA %d/%d":" · ROUND %d/%d","¡ROTA! · ":"BROKEN! · "," | Sin ver":" | Unseen"})
	_say(words,"Hola · RONDA 1/25","Hello · ROUND 1/25")
	_say(words,"Nivel máximo · Hola","Maximum level · Hello")
	_say(words,"Nivel 3","Level 3")
	_say(words,"¡ROTA! · Hola","BROKEN! · Hello")
	_say(words,"Hola | Sin ver","Hello | Unseen")
	words = Words.new()
	words.learn(load(Language.TEXTS[Language.ENGLISH]).texts())
	for joined: String in ["TU TURNO · RONDA 1/25","Cancelar · Sin explorar","Cancelar · Fuera de visión actual","Cancelar | Victoria pendiente de respuesta","Cancelar · 7 en peligro o sin recursos","NUEVA UNIDAD · Cancelar","MISIÓN INCOMPLETA · Cancelar","Cancelar · altura: +1 ATQ contra tierra baja","¡DESTRUIDA! · Cancelar"]:
		var shown: String = words.say(joined)
		for left: String in ["RONDA","explorar","visión","Victoria","peligro","UNIDAD","INCOMPLETA","tierra","DESTRUIDA","Cancelar"]:
			_check(not shown.contains(left),"queda en español: %s -> %s" % [joined,shown])
	_check(Language.current() == Language.SPANISH,"una prueba empieza en español")
	_check(TranslationServer.get_loaded_locales().is_empty(),"en español no hay ninguna capa")
	# Every translation keeps the gaps of its text.
	var texts: Dictionary = load(Language.TEXTS[Language.ENGLISH]).texts()
	var place := RegEx.create_from_string(Words.PLACE)
	var order := RegEx.create_from_string("\\{\\d\\}")
	for source: String in texts:
		var target: String = texts[source]
		_check(not target.strip_edges().is_empty(),"vacía: "+source)
		var holes := place.search_all(source).filter(func(m): return m.get_string() != "%%").size()
		var kept := place.search_all(target).filter(func(m): return m.get_string() != "%%").size()+order.search_all(target).size()
		_check(holes == kept,"huecos distintos: %s -> %s" % [source,target])
	var label := Label.new()
	label.text = "Cancelar"
	root.add_child(label)
	_check(Language.choose(Language.ENGLISH),"se guarda la elección")
	await process_frame
	await process_frame
	_check(label.text == "Cancelar","el texto del juego no cambia")
	_check(label.tr(label.text) == "Cancel","se muestra en inglés: "+label.tr(label.text))
	_check(Language.say("Cancelar") == "Cancel","lo pintado a mano también")
	Language._loaded = false
	_check(Language.choice() == Language.ENGLISH,"la elección sobrevive a cerrar")
	Language.choose(Language.SPANISH)
	_check(label.tr(label.text) == "Cancelar","vuelve al español")
	Language.choose(Language.ENGLISH)
	await process_frame
	print("LANGUAGE textos ",texts.size()," comprobaciones ",checks," fallos ",failures)
	if failures == 0:
		print("PASS language layer")
	quit(0 if failures == 0 else 1)