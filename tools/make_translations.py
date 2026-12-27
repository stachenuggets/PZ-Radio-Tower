"""Write the mod's translation files (Build 42 JSON format).

Run from the project root:  python tools/make_translations.py
Writes RadioMast/42/media/lua/shared/Translate/<LANG>/*.json for EN, ES, FR, DE and PTBR.
Strings not translated for a language fall back to English in the game.
"""
import json, os

LANGS = ["EN", "ES", "FR", "DE", "PTBR"]

# ---- player-facing text: key -> (EN, ES, FR, DE, PTBR). %1, %2, %3 are filled in by the game.
UI = {
    "IGUI_RadioMast_SiteHelp": ("Choose a clear 4 x 4 site within four tiles. Red squares are blocked.", "Elige una zona despejada de 4 x 4 a cuatro casillas o menos. Las casillas rojas están bloqueadas.", "Choisissez une zone dégagée de 4 x 4 à quatre cases maximum. Les cases rouges sont bloquées.", "Wähle eine freie Fläche von 4 x 4 Feldern in höchstens vier Feldern Entfernung. Rote Felder sind blockiert.", "Escolha uma área livre de 4 x 4 a até quatro quadrados de distância. Os quadrados vermelhos estão bloqueados."),
    "IGUI_RadioMast_TuneNoPower": ("This radio needs power.", "Esta radio necesita energía.", "Cette radio a besoin de courant.", "Dieses Funkgerät braucht Strom.", "Este rádio precisa de energia."),
    "IGUI_RadioMast_TuneRange": ("This radio cannot tune to %1 MHz.", "Esta radio no puede sintonizar %1 MHz.", "Cette radio ne peut pas capter la fréquence %1 MHz.", "Dieses Funkgerät kann %1 MHz nicht empfangen.", "Este rádio não consegue sintonizar %1 MHz."),
    "IGUI_RadioMast_Interference": ("Storm interference", "Interferencias por tormenta", "Interférences dues à la tempête", "Funkstörungen durch Unwetter", "Interferência da tempestade"),
    "IGUI_RadioMast_NamePrompt": ("Name this radio tower:", "Nombra esta torre de radio:", "Nommez cette tour radio :", "Benenne diesen Funkturm:", "Dê um nome a esta torre de rádio:"),
    "IGUI_RadioMast_NeedName": ("The tower needs a name.", "La torre necesita un nombre.", "La tour a besoin d'un nom.", "Der Turm braucht einen Namen.", "A torre precisa de um nome."),
    "IGUI_RadioMast_NeedSpace": ("I need a clear outdoor area, four squares wide.", "Necesito un área despejada al aire libre, de cuatro casillas de ancho.", "Il me faut une zone dégagée à l'extérieur, large de quatre cases.", "Ich brauche eine freie Fläche im Freien, vier Felder breit.", "Preciso de uma área livre ao ar livre, com quatro quadrados de largura."),
    "IGUI_RadioMast_NewMessage": ("New message", "Nuevo mensaje", "Nouveau message", "Neue Nachricht", "Nova mensagem"),
    "IGUI_RadioMast_To": ("To:", "Para:", "À :", "An:", "Para:"),
    "IGUI_RadioMast_Send": ("Send", "Enviar", "Envoyer", "Senden", "Enviar"),
    "IGUI_RadioMast_Cancel": ("Cancel", "Cancelar", "Annuler", "Abbrechen", "Cancelar"),
    "IGUI_RadioMast_Close": ("Close", "Cerrar", "Fermer", "Schließen", "Fechar"),
    "IGUI_RadioMast_Reply": ("Reply", "Responder", "Répondre", "Antworten", "Responder"),
    "IGUI_RadioMast_Delete": ("Delete", "Borrar", "Supprimer", "Löschen", "Apagar"),
    "IGUI_RadioMast_Rename": ("Rename", "Renombrar", "Renommer", "Umbenennen", "Renomear"),
    "IGUI_RadioMast_RenamePrompt": ("Tower name:", "Nombre de la torre:", "Nom de la tour :", "Name des Turms:", "Nome da torre:"),
    "IGUI_RadioMast_Private": ("The messages stored here are private to this tower's owners.", "Los mensajes guardados aquí son privados de los dueños de esta torre.", "Les messages stockés ici sont privés et réservés aux propriétaires de cette tour.", "Die hier gespeicherten Nachrichten sind privat und nur für die Besitzer dieses Turms.", "As mensagens guardadas aqui são privadas dos donos desta torre."),
    "IGUI_RadioMast_NoMessages": ("No messages.", "No hay mensajes.", "Aucun message.", "Keine Nachrichten.", "Nenhuma mensagem."),
    "IGUI_RadioMast_PickFirst": ("Pick a message first.", "Elige un mensaje primero.", "Choisissez d'abord un message.", "Wähle zuerst eine Nachricht.", "Escolha uma mensagem primeiro."),
    "IGUI_RadioMast_WriteFirst": ("I should write something first.", "Debería escribir algo primero.", "Je devrais d'abord écrire quelque chose.", "Ich sollte zuerst etwas schreiben.", "Devo escrever algo primeiro."),
    "IGUI_RadioMast_NoOther": ("There is no other tower to send to.", "No hay otra torre a la que enviar.", "Il n'y a pas d'autre tour où envoyer.", "Es gibt keinen anderen Turm, an den man senden kann.", "Não há outra torre para enviar."),
    "IGUI_RadioMast_Offline": ("(offline)", "(sin energía)", "(hors ligne)", "(offline)", "(offline)"),
    "IGUI_RadioMast_ToAll": ("All towers (general channel)", "Todas las torres (canal general)", "Toutes les tours (canal général)", "Alle Türme (allgemeiner Kanal)", "Todas as torres (canal geral)"),
    "IGUI_RadioMast_ToFaction": ("Faction: %1", "Facción: %1", "Faction : %1", "Fraktion: %1", "Facção: %1"),
    "IGUI_RadioMast_Condition": ("Condition: %1", "Estado: %1", "État : %1", "Zustand: %1", "Condição: %1"),
    "IGUI_RadioMast_SentAt": ("Sent %1", "Enviado %1", "Envoyé %1", "Gesendet %1", "Enviado %1"),
    "IGUI_RadioMast_DeliveredAt": ("Delivered %1", "Entregado %1", "Remis %1", "Zugestellt %1", "Entregue %1"),
    "IGUI_RadioMast_DayTime": ("Day %1, %2:%3", "Día %1, %2:%3", "Jour %1, %2:%3", "Tag %1, %2:%3", "Dia %1, %2:%3"),
    "IGUI_RadioMast_Sent": ("Message sent to %1.", "Mensaje enviado a %1.", "Message envoyé à %1.", "Nachricht an %1 gesendet.", "Mensagem enviada para %1."),
    "IGUI_RadioMast_SentMany": ("Message sent to %1 towers.", "Mensaje enviado a %1 torres.", "Message envoyé à %1 tours.", "Nachricht an %1 Türme gesendet.", "Mensagem enviada para %1 torres."),
    "IGUI_RadioMast_SentQueued": ("%1 has no power. The message will arrive when it comes back on.", "%1 no tiene energía. El mensaje llegará cuando la recupere.", "%1 n'a pas de courant. Le message arrivera quand il reviendra.", "%1 hat keinen Strom. Die Nachricht kommt an, sobald er wieder läuft.", "%1 está sem energia. A mensagem chegará quando voltar."),
    "IGUI_RadioMast_SentQueuedMany": ("Message sent to %1 towers. %2 have no power and will get it when they come back on.", "Mensaje enviado a %1 torres. %2 no tienen energía y lo recibirán cuando la recuperen.", "Message envoyé à %1 tours. %2 n'ont pas de courant et le recevront à son retour.", "Nachricht an %1 Türme gesendet. %2 haben keinen Strom und erhalten sie, sobald sie wieder laufen.", "Mensagem enviada para %1 torres. %2 estão sem energia e a receberão quando voltarem."),
    "IGUI_RadioMast_Alert": ("New message at %1", "Mensaje nuevo en %1", "Nouveau message à %1", "Neue Nachricht bei %1", "Nova mensagem em %1"),
    "IGUI_RadioMast_NetLine": ("[%1] %2: %3", "[%1] %2: %3", "[%1] %2 : %3", "[%1] %2: %3", "[%1] %2: %3"),
    "IGUI_RadioMast_Chan_general": ("General", "General", "Général", "Allgemein", "Geral"),
    "IGUI_RadioMast_Chan_faction": ("Faction", "Facción", "Faction", "Fraktion", "Facção"),
    "IGUI_RadioMast_Repaired": ("Repaired. Condition %1.", "Reparada. Estado %1.", "Réparée. État %1.", "Repariert. Zustand %1.", "Reparada. Condição %1."),
    "IGUI_RadioMast_Problem_NoTower": ("That tower no longer exists.", "Esa torre ya no existe.", "Cette tour n'existe plus.", "Dieser Turm existiert nicht mehr.", "Essa torre não existe mais."),
    "IGUI_RadioMast_Problem_TooFar": ("I need to be next to the tower.", "Tengo que estar junto a la torre.", "Je dois être à côté de la tour.", "Ich muss neben dem Turm stehen.", "Preciso estar ao lado da torre."),
    "IGUI_RadioMast_Problem_NoPower": ("The tower has no power.", "La torre no tiene energía.", "La tour n'a pas de courant.", "Der Turm hat keinen Strom.", "A torre está sem energia."),
    "IGUI_RadioMast_Problem_Broken": ("The tower is worn out. It needs repairs.", "La torre está desgastada. Necesita reparación.", "La tour est usée. Elle a besoin de réparations.", "Der Turm ist abgenutzt. Er muss repariert werden.", "A torre está desgastada. Precisa de reparos."),
    "IGUI_RadioMast_Problem_PickOther": ("Pick another tower to send to.", "Elige otra torre a la que enviar.", "Choisissez une autre tour.", "Wähle einen anderen Turm.", "Escolha outra torre para enviar."),
    "IGUI_RadioMast_Problem_EmptyMessage": ("The message is empty.", "El mensaje está vacío.", "Le message est vide.", "Die Nachricht ist leer.", "A mensagem está vazia."),
    "IGUI_RadioMast_Problem_Private": ("This tower's messages are private.", "Los mensajes de esta torre son privados.", "Les messages de cette tour sont privés.", "Die Nachrichten dieses Turms sind privat.", "As mensagens desta torre são privadas."),
    "IGUI_RadioMast_Problem_NotMine": ("This isn't my tower.", "Esta no es mi torre.", "Ce n'est pas ma tour.", "Das ist nicht mein Turm.", "Esta não é a minha torre."),
    "IGUI_RadioMast_Problem_FullCondition": ("It doesn't need repairs.", "No necesita reparaciones.", "Elle n'a pas besoin de réparations.", "Er braucht keine Reparatur.", "Não precisa de reparos."),
    "IGUI_RadioMast_Problem_NeedSkill": ("I need Electrical level %1.", "Necesito nivel %1 de Electricidad.", "Il me faut le niveau %1 en Électricité.", "Ich brauche Elektrik-Stufe %1.", "Preciso de Eletricidade nível %1."),
    "IGUI_RadioMast_Problem_NeedScrewdriver": ("I need a screwdriver.", "Necesito un destornillador.", "Il me faut un tournevis.", "Ich brauche einen Schraubendreher.", "Preciso de uma chave de fenda."),
    "IGUI_RadioMast_Problem_NeedParts": ("I need electronics scrap and electric wire.", "Necesito chatarra electrónica y cable eléctrico.", "Il me faut des déchets électroniques et du fil électrique.", "Ich brauche Elektronikschrott und Elektrokabel.", "Preciso de sucata eletrônica e fio elétrico."),
    "IGUI_RadioMast_Problem_AdminOnly": ("Admins only.", "Solo administradores.", "Réservé aux administrateurs.", "Nur für Admins.", "Somente administradores."),
    "IGUI_RadioMast_Problem_NoRecipients": ("There is no tower to deliver to.", "No hay ninguna torre a la que entregar.", "Il n'y a aucune tour où livrer.", "Es gibt keinen Turm, an den zugestellt werden kann.", "Não há nenhuma torre para entregar."),
    "IGUI_RadioMast_AdminTitle": ("Radio Tower Admin", "Administración de torres de radio", "Administration des tours radio", "Funkturm-Verwaltung", "Administração das torres de rádio"),
    "IGUI_RadioMast_AdminRefresh": ("Refresh", "Actualizar", "Actualiser", "Aktualisieren", "Atualizar"),
    "IGUI_RadioMast_AdminTeleport": ("Teleport", "Teletransportar", "Téléporter", "Teleportieren", "Teletransportar"),
    "IGUI_RadioMast_AdminWipe": ("Delete mail", "Borrar mensajes", "Effacer les messages", "Nachrichten löschen", "Apagar mensagens"),
    "IGUI_RadioMast_AdminRemove": ("Remove tower", "Eliminar torre", "Supprimer la tour", "Turm entfernen", "Remover torre"),
    "IGUI_RadioMast_AdminConfirmRemove": ("Remove the tower \"%1\" and all of its messages?", "¿Eliminar la torre \"%1\" y todos sus mensajes?", "Supprimer la tour « %1 » et tous ses messages ?", "Den Turm \"%1\" und alle seine Nachrichten entfernen?", "Remover a torre \"%1\" e todas as suas mensagens?"),
    "IGUI_RadioMast_AdminOn": ("on", "con energía", "allumée", "an", "ligada"),
    "IGUI_RadioMast_AdminOff": ("off", "sin energía", "éteinte", "aus", "desligada"),
    "IGUI_RadioMast_AdminStats": ("unread %1, messages %2, condition %3", "sin leer %1, mensajes %2, estado %3", "non lus %1, messages %2, état %3", "ungelesen %1, Nachrichten %2, Zustand %3", "não lidas %1, mensagens %2, condição %3"),
    "IGUI_RadioMast_AdminGone": ("gone: moved or destroyed", "ausente: movida o destruida", "disparue : déplacée ou détruite", "weg: versetzt oder zerstört", "ausente: movida ou destruída"),
    "IGUI_RadioMast_AdminPurge": ("Remove unnamed", "Eliminar sin nombre", "Supprimer les sans-nom", "Unbenannte entfernen", "Remover sem nome"),
    "IGUI_RadioMast_AdminSweep": ("Clean stray pieces nearby", "Limpiar piezas sueltas cercanas", "Nettoyer les pièces orphelines proches", "Verwaiste Teile in der Nähe entfernen", "Limpar peças soltas por perto"),
    "IGUI_RadioMast_AdminConfirmPurge": ("Remove all %1 unnamed towers and their messages?", "¿Eliminar las %1 torres sin nombre y sus mensajes?", "Supprimer les %1 tours sans nom et leurs messages ?", "Alle %1 unbenannten Türme und ihre Nachrichten entfernen?", "Remover as %1 torres sem nome e suas mensagens?"),
    "IGUI_RadioMast_AdminNothingToPurge": ("No unnamed towers.", "No hay torres sin nombre.", "Aucune tour sans nom.", "Keine unbenannten Türme.", "Nenhuma torre sem nome."),
    "IGUI_RadioMast_AdminPurged": ("Removed %1 unnamed towers.", "Se eliminaron %1 torres sin nombre.", "%1 tours sans nom supprimées.", "%1 unbenannte Türme entfernt.", "%1 torres sem nome removidas."),
    "IGUI_RadioMast_AdminSweepDone": ("Removed %1 stray tower pieces near you.", "Se eliminaron %1 piezas sueltas cerca de ti.", "%1 pièces orphelines supprimées près de vous.", "%1 verwaiste Turmteile in deiner Nähe entfernt.", "%1 peças soltas removidas perto de você."),
}

CONTEXT = {
    "ContextMenu_RadioMast_Tune": ("Tune to tower (%1 MHz)", "Sintonizar la torre (%1 MHz)", "Se régler sur la tour (%1 MHz)", "Turmfrequenz einstellen (%1 MHz)", "Sintonizar a torre (%1 MHz)"),
    "ContextMenu_RadioMast_Build": ("Build Radio Tower", "Construir torre de radio", "Construire une tour radio", "Funkturm bauen", "Construir torre de rádio"),
    "ContextMenu_RadioMast_Messages": ("Tower Messages", "Mensajes de la torre", "Messages de la tour", "Turm-Nachrichten", "Mensagens da torre"),
    "ContextMenu_RadioMast_Repair": ("Repair Radio Tower", "Reparar torre de radio", "Réparer la tour radio", "Funkturm reparieren", "Reparar torre de rádio"),
    "ContextMenu_RadioMast_Admin": ("Radio Tower Admin", "Administrar torres de radio", "Administrer les tours radio", "Funkturm-Verwaltung", "Administrar torres de rádio"),
}

ITEMS = {
    "RadioMast.RadioMastKit": ("Radio Tower Kit", "Kit de torre de radio", "Kit de tour radio", "Funkturm-Bausatz", "Kit de torre de rádio"),
    "RadioMast.RadioMastUnit": ("Radio Tower", "Torre de radio", "Tour radio", "Funkturm", "Torre de rádio"),
}

TOOLTIP = {
    "Tooltip_RadioMastKit": (
        "Build a radio tower outdoors. Radios near a powered tower get a map-wide range.",
        "Construye una torre de radio al aire libre. Las radios cerca de una torre con energía alcanzan todo el mapa.",
        "Construisez une tour radio à l'extérieur. Les radios près d'une tour alimentée portent sur toute la carte.",
        "Baue einen Funkturm im Freien. Funkgeräte in der Nähe eines Turms mit Strom reichen über die ganze Karte.",
        "Construa uma torre de rádio ao ar livre. Rádios perto de uma torre com energia alcançam o mapa inteiro."),
}

RECIPES = {
    "CraftRadioMastKit": ("Craft Radio Tower Kit", "Fabricar kit de torre de radio", "Fabriquer un kit de tour radio", "Funkturm-Bausatz herstellen", "Fabricar kit de torre de rádio"),
}

MOVEABLES = {
    "Radio_Tower_Cabinet": ("Radio Tower", "Torre de radio", "Tour radio", "Funkturm", "Torre de rádio"),
}

SANDBOX = {
    "Sandbox_RadioMast_StormInterference": ("Storm interference", "Interferencias por tormenta", "Interférences dues aux tempêtes", "Funkstörungen durch Unwetter", "Interferência de tempestades"),
    "Sandbox_RadioMast_StormInterference_tooltip": ("Storms and blizzards add a burst of static to live general broadcasts. Messages are always preserved.", "Las tormentas y ventiscas añaden un breve ruido de estática a las transmisiones en directo del canal general. Los mensajes siempre se conservan.", "Les tempêtes et les blizzards provoquent un bref grésillement pendant les émissions en direct sur le canal général. Les messages sont toujours conservés.", "Bei Unwettern und Schneestürmen rauscht es bei Live-Durchsagen auf dem allgemeinen Kanal kurz. Alle Nachrichten bleiben erhalten.", "Tempestades e nevascas causam um breve chiado nas transmissões ao vivo do canal geral. As mensagens são sempre preservadas."),
    "Sandbox_RadioMast": ("Radio Tower", "Torre de radio", "Tour radio", "Funkturm", "Torre de rádio"),
    "Sandbox_RadioMast_Radius": ("Boost radius", "Radio de refuerzo", "Rayon d'amplification", "Verstärkungsradius", "Raio de reforço"),
    "Sandbox_RadioMast_Radius_tooltip": ("Radios within this many tiles of a powered tower get the boosted range.", "Las radios a esta distancia (en casillas) de una torre con energía reciben el alcance reforzado.", "Les radios à cette distance (en cases) d'une tour alimentée reçoivent la portée amplifiée.", "Funkgeräte in diesem Umkreis (in Feldern) eines Turms mit Strom erhalten die erhöhte Reichweite.", "Rádios a esta distância (em quadrados) de uma torre com energia recebem o alcance reforçado."),
    "Sandbox_RadioMast_BoostRange": ("Boosted range", "Alcance reforzado", "Portée amplifiée", "Erhöhte Reichweite", "Alcance reforçado"),
    "Sandbox_RadioMast_BoostRange_tooltip": ("Transmit range given to radios near a powered tower. The map is about 20000 tiles wide.", "Alcance de transmisión que reciben las radios cerca de una torre con energía. El mapa mide unas 20000 casillas.", "Portée d'émission donnée aux radios près d'une tour alimentée. La carte fait environ 20000 cases de large.", "Sendereichweite für Funkgeräte nahe einem Turm mit Strom. Die Karte ist etwa 20000 Felder breit.", "Alcance de transmissão dado aos rádios perto de uma torre com energia. O mapa tem cerca de 20000 quadrados de largura."),
    "Sandbox_RadioMast_RequirePower": ("Towers need power", "Las torres necesitan energía", "Les tours ont besoin de courant", "Türme brauchen Strom", "As torres precisam de energia"),
    "Sandbox_RadioMast_RequirePower_tooltip": ("Off: towers always work. On: they need mains power (before the shutoff), a generator or Live Wire.", "Desactivado: las torres siempre funcionan. Activado: necesitan red eléctrica (antes del corte), un generador o Live Wire.", "Désactivé : les tours fonctionnent toujours. Activé : elles ont besoin du réseau (avant la coupure), d'un générateur ou de Live Wire.", "Aus: Türme funktionieren immer. An: Sie brauchen Netzstrom (vor dem Ausfall), einen Generator oder Live Wire.", "Desativado: as torres sempre funcionam. Ativado: precisam da rede elétrica (antes do corte), de um gerador ou do Live Wire."),
    "Sandbox_RadioMast_Watts": ("Power draw (W)", "Consumo (W)", "Consommation (W)", "Leistungsaufnahme (W)", "Consumo (W)"),
    "Sandbox_RadioMast_Watts_tooltip": ("Power a running tower draws from a Live Wire network.", "Energía que consume una torre en marcha de una red Live Wire.", "Puissance qu'une tour en marche tire d'un réseau Live Wire.", "Leistung, die ein laufender Turm aus einem Live-Wire-Netz zieht.", "Energia que uma torre em funcionamento consome de uma rede Live Wire."),
    "Sandbox_RadioMast_WearDays": ("Days until worn out", "Días hasta el desgaste", "Jours avant usure", "Tage bis zur Abnutzung", "Dias até o desgaste"),
    "Sandbox_RadioMast_WearDays_tooltip": ("In-game days a running tower lasts before it needs repairs. 0 = never wears out.", "Días de juego que dura una torre en marcha antes de necesitar reparación. 0 = no se desgasta.", "Jours de jeu qu'une tour en marche dure avant d'avoir besoin de réparations. 0 = ne s'use jamais.", "Spieltage, die ein laufender Turm hält, bevor er repariert werden muss. 0 = nutzt sich nie ab.", "Dias de jogo que uma torre em funcionamento dura antes de precisar de reparos. 0 = nunca se desgasta."),
    "Sandbox_RadioMast_AttractRadius": ("Noise radius", "Radio de ruido", "Rayon de bruit", "Lärmradius", "Raio de ruído"),
    "Sandbox_RadioMast_AttractRadius_tooltip": ("How far zombies hear a running tower. 0 = silent.", "A qué distancia oyen los zombis una torre en marcha. 0 = silenciosa.", "À quelle distance les zombies entendent une tour en marche. 0 = silencieuse.", "Wie weit Zombies einen laufenden Turm hören. 0 = lautlos.", "A que distância os zumbis ouvem uma torre em funcionamento. 0 = silenciosa."),
    "Sandbox_RadioMast_NetworkFrequency": ("Network frequency", "Frecuencia de la red", "Fréquence du réseau", "Netzwerkfrequenz", "Frequência da rede"),
    "Sandbox_RadioMast_NetworkFrequency_tooltip": ("Radios tuned to this frequency, near a powered tower, hear general-channel messages.", "Las radios sintonizadas en esta frecuencia, cerca de una torre con energía, oyen los mensajes del canal general.", "Les radios réglées sur cette fréquence, près d'une tour alimentée, entendent les messages du canal général.", "Funkgeräte auf dieser Frequenz nahe einem Turm mit Strom hören Nachrichten des allgemeinen Kanals.", "Rádios sintonizados nesta frequência, perto de uma torre com energia, ouvem as mensagens do canal geral."),
    "Sandbox_RadioMast_MaxMessages": ("Messages per tower", "Mensajes por torre", "Messages par tour", "Nachrichten pro Turm", "Mensagens por torre"),
    "Sandbox_RadioMast_MaxMessages_tooltip": ("How many messages each tower keeps. Older ones are dropped.", "Cuántos mensajes guarda cada torre. Los más antiguos se descartan.", "Combien de messages chaque tour conserve. Les plus anciens sont supprimés.", "Wie viele Nachrichten jeder Turm speichert. Ältere werden verworfen.", "Quantas mensagens cada torre guarda. As mais antigas são descartadas."),
    "Sandbox_RadioMast_KitLoot": ("Kit loot multiplier", "Multiplicador de botín del kit", "Multiplicateur de butin du kit", "Beute-Multiplikator für den Bausatz", "Multiplicador de loot do kit"),
    "Sandbox_RadioMast_KitLoot_tooltip": ("How often the Radio Tower Kit is found as loot (ham radio shops, army electronics storage, radio factories, control rooms). 1 = default, 0 = never found, only crafted. Applies to containers not yet looted.", "Con qué frecuencia se encuentra el kit de torre de radio como botín (tiendas de radioaficionados, almacenes de electrónica del ejército, fábricas de radios, salas de control). 1 = normal, 0 = nunca, solo se fabrica. Se aplica a contenedores aún sin saquear.", "À quelle fréquence le kit de tour radio se trouve en butin (magasins de radio amateur, stocks d'électronique de l'armée, usines de radios, salles de contrôle). 1 = normal, 0 = jamais, uniquement fabriqué. S'applique aux conteneurs pas encore fouillés.", "Wie oft der Funkturm-Bausatz als Beute gefunden wird (Amateurfunk-Läden, Armee-Elektroniklager, Funkfabriken, Kontrollräume). 1 = Standard, 0 = nie, nur herstellbar. Gilt für noch nicht geplünderte Behälter.", "Com que frequência o kit de torre de rádio é encontrado como loot (lojas de radioamador, depósitos de eletrônicos do exército, fábricas de rádios, salas de controle). 1 = padrão, 0 = nunca, só fabricado. Vale para recipientes ainda não saqueados."),
}

FILES = {"IG_UI.json": UI, "ContextMenu.json": CONTEXT, "ItemName.json": ITEMS, "Tooltip.json": TOOLTIP,
         "Recipes.json": RECIPES, "Moveables.json": MOVEABLES, "Sandbox.json": SANDBOX}


def main():
    from pathlib import Path
    for source in sorted(Path(__file__).parent.glob("i18n_*.json")):
        for key, values in json.loads(source.read_text(encoding="utf-8-sig")).items():
            if len(values)!=len(LANGS) or not all(isinstance(v,str) and v.strip() for v in values):
                raise ValueError("Missing translation for "+key)
            table = CONTEXT if key.startswith("ContextMenu_") else SANDBOX if key.startswith("Sandbox_") else UI
            if key in table and list(table[key])!=values:
                raise ValueError("Conflicting translation for "+key)
            table[key] = values
    root = os.path.join(os.path.dirname(__file__), "..", "RadioMast", "42", "media", "lua", "shared", "Translate")
    n = 0
    for i, lang in enumerate(LANGS):
        d = os.path.join(root, lang)
        os.makedirs(d, exist_ok=True)
        for fname, table in FILES.items():
            out = {k: v[i] for k, v in table.items()}
            with open(os.path.join(d, fname), "w", encoding="utf-8") as f:
                json.dump(out, f, ensure_ascii=False, indent=4)
                f.write("\n")
            n += 1
    print("wrote %d files for %s" % (n, ", ".join(LANGS)))


if __name__ == "__main__":
    main()
