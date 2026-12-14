#!/usr/bin/env python3
"""Adds the world-pack paywall strings (9 locales) to Kern's String Catalog. Idempotent.

Run once after changing a string here; scripts/check_xcstrings.py is the gate.
"""
import json
import os

PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Kern/Resources/Localizable.xcstrings")
L = ["de", "es", "fr", "it", "ja", "ko", "pt-BR", "zh-Hans"]
# The two shared paywall lines (MillerSuite SuiteCopy); the English must match them exactly.
NOTE = "Paid features are completely optional. This is one of more than 24 apps maintained by one person in his spare time, and they don't earn enough to live on. Your support funds new features and the fixes each new device and software update requires. If you find it useful, it is appreciated, and the free app stays free either way."
SUBONLY = "A subscription. Cancel any time in your Apple Account settings; a one-time unlock inside each app remains available."

S = {
    "World Packs": ["Welten-Pakete", "Paquetes de mundos", "Packs de mondes", "Pacchetti di mondi", "ワールドパック", "월드 팩", "Pacotes de mundos", "世界包"],
    "Worlds are scenery and music. Every mode, every puzzle and the daily leaderboard stay free in every world.": [
        "Welten sind Kulisse und Musik. Jeder Modus, jedes Rätsel und die Tagesrangliste bleiben in jeder Welt kostenlos.",
        "Los mundos son decorado y música. Todos los modos, todos los acertijos y la clasificación diaria siguen siendo gratis en cada mundo.",
        "Les mondes sont un décor et une musique. Tous les modes, toutes les grilles et le classement du jour restent gratuits dans chaque monde.",
        "I mondi sono scenario e musica. Ogni modalità, ogni puzzle e la classifica giornaliera restano gratuiti in ogni mondo.",
        "ワールドは背景と音楽です。すべてのモード、すべてのパズル、デイリーランキングは、どのワールドでも無料のままです。",
        "월드는 배경과 음악입니다. 모든 모드, 모든 퍼즐, 일일 순위표는 어느 월드에서든 계속 무료입니다.",
        "Os mundos são cenário e música. Todos os modos, todos os quebra-cabeças e o ranking diário continuam gratuitos em cada mundo.",
        "世界只是场景和音乐。所有模式、所有谜题和每日排行榜在每个世界中都保持免费。"],
    "Choose one pack free. It's yours to keep.": [
        "Wähle ein Paket gratis. Es gehört dir für immer.", "Elige un paquete gratis. Es tuyo para siempre.", "Choisissez un pack gratuit. Il est à vous pour toujours.",
        "Scegli un pacchetto gratis. È tuo per sempre.", "パックを 1 つ無料で選べます。ずっとあなたのものです。", "팩 하나를 무료로 고르세요. 계속 사용할 수 있습니다.",
        "Escolha um pacote grátis. Ele é seu para sempre.", "免费选择一个包，永久属于你。"],
    "Always free: %@": ["Immer kostenlos: %@", "Siempre gratis: %@", "Toujours gratuits : %@", "Sempre gratis: %@", "いつでも無料: %@", "항상 무료: %@", "Sempre grátis: %@", "始终免费：%@"],
    "One purchase per pack, yours on every device signed in to your Apple Account.": [
        "Ein Kauf pro Paket, gültig auf jedem Gerät mit deinem Apple-Account.", "Una compra por paquete, válida en todos los dispositivos con tu cuenta de Apple.",
        "Un achat par pack, valable sur tous les appareils connectés à votre compte Apple.", "Un acquisto per pacchetto, valido su ogni dispositivo con il tuo account Apple.",
        "パックごとに 1 回の購入で、Apple アカウントでサインインしているすべてのデバイスで使えます。", "팩마다 한 번 구매하면 Apple 계정으로 로그인한 모든 기기에서 사용할 수 있습니다.",
        "Uma compra por pacote, válida em todos os dispositivos com sua Conta Apple.", "每个包只需购买一次，登录同一 Apple 账户的所有设备均可使用。"],
    "Restore Purchases": ["Käufe wiederherstellen", "Restaurar compras", "Restaurer les achats", "Ripristina acquisti", "購入を復元", "구입 복원", "Restaurar compras", "恢复购买"],
    "Your free pack": ["Dein kostenloses Paket", "Tu paquete gratis", "Votre pack gratuit", "Il tuo pacchetto gratis", "無料のパック", "무료 팩", "Seu pacote grátis", "你的免费包"],
    "Unlocked": ["Freigeschaltet", "Desbloqueado", "Débloqué", "Sbloccato", "解除済み", "잠금 해제됨", "Desbloqueado", "已解锁"],
    "Take free": ["Gratis nehmen", "Elegir gratis", "Prendre gratuit", "Scegli gratis", "無料で選ぶ", "무료로 받기", "Pegar grátis", "免费领取"],
    "Unlock for %@": ["Für %@ freischalten", "Desbloquear por %@", "Débloquer pour %@", "Sblocca per %@", "%@で解除", "%@에 잠금 해제", "Desbloquear por %@", "以 %@ 解锁"],
    "Unlock": ["Freischalten", "Desbloquear", "Débloquer", "Sblocca", "解除", "잠금 해제", "Desbloquear", "解锁"],
    "Player Won": ["Player Won"] * 8,
    "Ultimate": ["Ultimate"] * 8,
    "Player Won unlocks every world pack here, and the paid extras in the other Player Won games, while you subscribe.": [
        "Player Won schaltet hier jedes Welten-Paket frei, dazu die kostenpflichtigen Extras der anderen Player-Won-Spiele, solange du abonniert bist.",
        "Player Won desbloquea aquí todos los paquetes de mundos y los extras de pago de los demás juegos de Player Won mientras estés suscrito.",
        "Player Won débloque ici tous les packs de mondes, ainsi que les extras payants des autres jeux Player Won, tant que vous êtes abonné.",
        "Player Won sblocca qui tutti i pacchetti di mondi e gli extra a pagamento degli altri giochi Player Won, finché sei abbonato.",
        "Player Won に登録している間、このアプリのすべてのワールドパックと、他の Player Won ゲームの有料エクストラが使えます。",
        "Player Won을 구독하는 동안 이 앱의 모든 월드 팩과 다른 Player Won 게임의 유료 추가 기능을 사용할 수 있습니다.",
        "O Player Won desbloqueia aqui todos os pacotes de mundos e os extras pagos dos outros jogos do Player Won enquanto você for assinante.",
        "订阅 Player Won 期间，可使用本应用的所有世界包，以及其他 Player Won 游戏中的付费附加内容。"],
    "Player Won is active. Every pack is unlocked.": [
        "Player Won ist aktiv. Alle Pakete sind freigeschaltet.", "Player Won está activo. Todos los paquetes están desbloqueados.", "Player Won est actif. Tous les packs sont débloqués.",
        "Player Won è attivo. Tutti i pacchetti sono sbloccati.", "Player Won は有効です。すべてのパックが解除されています。", "Player Won이 활성화되었습니다. 모든 팩이 잠금 해제되었습니다.",
        "O Player Won está ativo. Todos os pacotes estão desbloqueados.", "Player Won 已生效，所有包均已解锁。"],
    "Open the app where you subscribed to refresh it, or subscribe here.": [
        "Öffne die App, in der du abonniert hast, um das Abo zu aktualisieren, oder abonniere hier.", "Abre la app donde te suscribiste para actualizarlo, o suscríbete aquí.",
        "Ouvrez l'app où vous vous êtes abonné pour l'actualiser, ou abonnez-vous ici.", "Apri l'app in cui ti sei abbonato per aggiornarlo, oppure abbonati qui.",
        "登録したアプリを開いて更新するか、ここで登録してください。", "구독한 앱을 열어 갱신하거나 여기에서 구독하세요.",
        "Abra o app em que você assinou para atualizar, ou assine aqui.", "请打开订阅时使用的应用以刷新，或在此订阅。"],
    "%@, %@ a year": ["%@, %@ pro Jahr", "%@, %@ al año", "%@, %@ par an", "%@, %@ all'anno", "%@、年額 %@", "%@, 연 %@", "%@, %@ por ano", "%@，每年 %@"],
    "%@, %@ a month": ["%@, %@ pro Monat", "%@, %@ al mes", "%@, %@ par mois", "%@, %@ al mese", "%@、月額 %@", "%@, 월 %@", "%@, %@ por mês", "%@，每月 %@"],
    "Opens the world packs.": ["Öffnet die Welten-Pakete.", "Abre los paquetes de mundos.", "Ouvre les packs de mondes.", "Apre i pacchetti di mondi.", "ワールドパックを開きます。", "월드 팩을 엽니다.", "Abre os pacotes de mundos.", "打开世界包。"],
    "Open Air": ["Freie Natur", "Aire libre", "Plein air", "All'aria aperta", "アウトドア", "야외", "Ao ar livre", "户外"],
    "The Study": ["Das Studierzimmer", "El estudio", "Le bureau", "Lo studio", "書斎", "서재", "O escritório", "书房"],
    "Fall": ["Herbst", "Otoño", "Automne", "Autunno", "秋", "가을", "Outono", "秋季"],
    "Winter": ["Winter", "Invierno", "Hiver", "Inverno", "冬", "겨울", "Inverno", "冬季"],
    "Bright Days": ["Sonnige Tage", "Días de sol", "Beaux jours", "Giorni luminosi", "晴れの日", "화창한 날", "Dias de sol", "明媚时光"],
    "No earlier purchase was found for this Apple Account.": [
        "Für diesen Apple-Account wurde kein früherer Kauf gefunden.", "No se encontró ninguna compra anterior para esta cuenta de Apple.", "Aucun achat antérieur n'a été trouvé pour ce compte Apple.",
        "Nessun acquisto precedente trovato per questo account Apple.", "この Apple アカウントでは以前の購入が見つかりませんでした。", "이 Apple 계정에서 이전 구입 내역을 찾을 수 없습니다.",
        "Nenhuma compra anterior foi encontrada para esta Conta Apple.", "未找到此 Apple 账户的早前购买记录。"],
    NOTE: [
        "Kostenpflichtige Funktionen sind völlig optional. Dies ist eine von mehr als 24 Apps, die eine einzelne Person in ihrer Freizeit pflegt, und sie reichen nicht zum Leben. Deine Unterstützung finanziert neue Funktionen und die Korrekturen, die jedes neue Gerät und jedes Software-Update erfordert. Wenn du die App nützlich findest, freue ich mich darüber – und die kostenlose App bleibt in jedem Fall kostenlos.",
        "Las funciones de pago son totalmente opcionales. Esta es una de más de 24 apps que mantiene una sola persona en su tiempo libre, y no dan lo suficiente para vivir. Tu apoyo financia nuevas funciones y las correcciones que exige cada dispositivo y actualización de software. Si te resulta útil, se agradece, y la app gratuita seguirá siendo gratuita de todos modos.",
        "Les fonctionnalités payantes sont entièrement facultatives. Cette app fait partie de plus de 24 apps maintenues par une seule personne sur son temps libre, et elles ne rapportent pas de quoi vivre. Votre soutien finance de nouvelles fonctionnalités et les correctifs que demandent chaque nouvel appareil et chaque mise à jour logicielle. Si elle vous est utile, c'est apprécié, et l'app gratuite reste gratuite dans tous les cas.",
        "Le funzioni a pagamento sono del tutto facoltative. Questa è una delle oltre 24 app mantenute da una sola persona nel tempo libero, e non rendono abbastanza per vivere. Il tuo sostegno finanzia nuove funzioni e le correzioni richieste da ogni nuovo dispositivo e aggiornamento software. Se la trovi utile, è apprezzato, e l'app gratuita resta gratuita in ogni caso.",
        "有料機能はあくまで任意です。これは 1 人が空き時間に保守している 24 以上のアプリのひとつで、収益だけでは生活できません。いただいた支援は、新機能や、新しいデバイスやソフトウェアのアップデートごとに必要な修正に充てられます。役に立つと感じていただけたら嬉しいです。無料版はこれからも無料のままです。",
        "유료 기능은 전적으로 선택 사항입니다. 이 앱은 한 사람이 여가 시간에 관리하는 24개 이상의 앱 중 하나이며, 수익만으로는 생계를 유지할 수 없습니다. 여러분의 후원은 새로운 기능과 새 기기 및 소프트웨어 업데이트마다 필요한 수정에 쓰입니다. 유용하다면 감사한 일이며, 무료 앱은 어느 쪽이든 계속 무료입니다.",
        "Os recursos pagos são totalmente opcionais. Este é um de mais de 24 apps mantidos por uma só pessoa no tempo livre, e eles não rendem o suficiente para viver. Seu apoio financia novos recursos e as correções que cada novo dispositivo e atualização de software exige. Se você acha útil, é muito apreciado, e o app gratuito continua gratuito de qualquer forma.",
        "付费功能完全是可选的。这是由一个人利用业余时间维护的 24 多款应用之一，这些应用的收入不足以维持生计。你的支持将用于开发新功能，以及应对每款新设备和每次软件更新所需的修复。如果你觉得它有用，我会十分感激；无论如何，免费版都会一直免费。"],
    SUBONLY: [
        "Ein Abonnement. Jederzeit in den Einstellungen deines Apple-Accounts kündbar; eine einmalige Freischaltung innerhalb jeder App bleibt weiterhin möglich.",
        "Una suscripción. Cancélala cuando quieras en los ajustes de tu cuenta de Apple; el desbloqueo único dentro de cada app sigue disponible.",
        "Un abonnement. Résiliable à tout moment dans les réglages de votre compte Apple ; un déblocage unique dans chaque app reste disponible.",
        "Un abbonamento. Annullalo quando vuoi nelle impostazioni del tuo account Apple; lo sblocco una tantum dentro ogni app resta disponibile.",
        "サブスクリプションです。Apple アカウントの設定からいつでも解約できます。各アプリ内での買い切りの解除も引き続きご利用いただけます。",
        "구독입니다. Apple 계정 설정에서 언제든지 취소할 수 있으며, 각 앱 안의 일회성 잠금 해제도 계속 이용할 수 있습니다.",
        "Uma assinatura. Cancele quando quiser nos ajustes da sua Conta Apple; o desbloqueio único dentro de cada app continua disponível.",
        "这是订阅服务，可随时在 Apple 账户设置中取消；每个应用内的一次性解锁仍然可用。"],
    "Monthly": ["Monatlich", "Mensual", "Mensuel", "Mensile", "月額", "월간", "Mensal", "按月"],
    "Yearly": ["Jährlich", "Anual", "Annuel", "Annuale", "年額", "연간", "Anual", "按年"],
    "Save %lld%%": ["%lld %% sparen", "Ahorra un %lld %%", "Économisez %lld %%", "Risparmia il %lld%%", "%lld%%お得", "%lld%% 절약", "Economize %lld%%", "省 %lld%%"],
    "%lld-day free trial": ["%lld Tage gratis testen", "Prueba gratis de %lld días", "Essai gratuit de %lld jours", "Prova gratuita di %lld giorni", "%lld日間の無料トライアル", "%lld일 무료 체험", "Teste grátis por %lld dias", "%lld 天免费试用"],
    "per month": ["pro Monat", "al mes", "par mois", "al mese", "月", "월", "por mês", "每月"],
    "per year": ["pro Jahr", "al año", "par an", "all'anno", "年", "년", "por ano", "每年"],
    "Subscribe": ["Abonnieren", "Suscribirme", "S'abonner", "Abbonati", "登録する", "구독하기", "Assinar", "订阅"],
}

d = json.load(open(PATH, encoding="utf-8"))
for key, vals in S.items():
    assert len(vals) == 8, key
    entry = d["strings"].setdefault(key, {})
    entry.setdefault("extractionState", "manual")
    loc = entry.setdefault("localizations", {})
    loc["en"] = {"stringUnit": {"state": "translated", "value": key}}
    for lang, v in zip(L, vals):
        loc[lang] = {"stringUnit": {"state": "translated", "value": v}}
with open(PATH, "w", encoding="utf-8") as f:
    f.write(json.dumps(d, ensure_ascii=False, indent=2) + "\n")
print("ok", len(S))
