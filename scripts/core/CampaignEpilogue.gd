extends RefCounted

# What is told after the last mission. The war of the fifty chapters ends as
# the player's decisions have earned. Then the network, whole again, delivers
# an answer that was waiting since the night of the blackout. Earlier chapters
# prepare it: the packet out of sequence (1), the nine minutes in which nobody
# received the complete alarm (31) and the eighth signal (48).
const Peace = preload("res://scripts/core/CampaignPriceOfPeace.gd")
const Outcome = preload("res://scripts/core/CampaignMeridianOutcome.gd")
const CHAPTER := 50

# Each peace hears it in its own way.
const HEARD := {
	"armistice":"Las ocho delegaciones lo escuchan en la misma sala. Nadie pregunta quién habla. Todas miran la mesa.",
	"iron":"El mando ordena cerrar el canal. El canal no se cierra.",
	"borders":"Cada estado lo recibe por su lado. Ninguno avisa a los demás."
}

static func title(state: Dictionary) -> String:
	return Outcome.NAMES.get(state.get("context",""),"")

# "kind" is what the screen draws; the paragraphs arrive one after another.
static func scenes(state: Dictionary) -> Array[Dictionary]:
	var peace: String = title(state)
	return [
		{"kind":"light","over":"LA RED DE MERIDIAN","title":"VUELVE LA LUZ","words":[
			"Nudo a nudo, la red se enciende por primera vez desde el apagón."]},
		{"kind":"peace","over":"TU FINAL","title":peace.to_upper(),"words":[
			Peace.closing(state).trim_prefix(peace+". ")]},
		{"kind":"queue","over":"NUDO SIETE  ·  NOCHE DEL APAGÓN","title":"MENSAJES SIN ENTREGAR","words":[
			"Con la red completa, Nudo Siete vacía su memoria.",
			"\n23:42    Fuego en la conexión. Pedimos ayuda.",
			"23:44    ¿Alguien nos recibe?",
			"23:51    Fin de la señal.",
			"\nNueve minutos de alarma. El expediente dice que nadie contestó.",
			"\n1 RESPUESTA EN ESPERA"]},
		{"kind":"voice","over":"RESPUESTA  ·  23:45","title":"","words":[
			"«Aquí Nudo Ocho. Los recibimos, Nudo Siete.»",
			"«Aguanten. Vamos en camino.»",
			"\n"+HEARD.get(state.get("context",""),"")]},
		{"kind":"plan","over":"ORDEN ÓNIX  ·  ARCHIVO","title":"NO EXISTE NINGÚN NUDO OCHO","words":[
			"En los mapas, Meridian tiene siete nudos.",
			"\nEn el plano original, de hace treinta y dos años, tiene ocho.",
			"\nAl pie hay ocho firmas. Una por cada nación."]},
		{"kind":"radar","over":"COSTA DEL DOMINIO TURQUESA  ·  04:09","title":"VAMOS EN CAMINO","words":[
			"Un contacto entra por el borde del mapa.",
			"Después, doce.",
			"Después, el radar deja de contar."]},
		{"kind":"end","over":"FIN DE LA PRIMERA PARTE","title":"CONTINUARÁ","words":[
			"Acabas de terminar una guerra.",
			"Alguien viene a preguntar por qué empezó."]}
	]