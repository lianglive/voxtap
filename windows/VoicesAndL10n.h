// VoicesAndL10n.h — Built-in 10-language localization (Follow System) & official TTS voice catalogs for VoxTap Windows.
// Zero third-party dependencies. MIT License.
#pragma once
#include <string>
#include <unordered_map>
#include <vector>

namespace voxtap {

enum class AppLang { System, En, Zh, ZhHant, Ja, Ko, Es, Fr, De, Pt, Ru };

struct LangMeta {
    AppLang lang;
    const char* code;
    const char* menuLabel;
};

inline const std::vector<LangMeta>& allLanguages() {
    static const std::vector<LangMeta> list = {
        {AppLang::System, "system", "Follow System"},
        {AppLang::En,     "en",     "English"},
        {AppLang::Zh,     "zh",     "\xE7\xAE\x80\xE4\xBD\x93\xE4\xB8\xAD\xE6\x96\x87"},
        {AppLang::ZhHant, "zhHant", "\xE7\xB9\x81\xE9\xAB\x94\xE4\xB8\xAD\xE6\x96\x87"},
        {AppLang::Ja,     "ja",     "\xE6\x97\xA5\xE6\x9C\xAC\xE8\xAA\x9E"},
        {AppLang::Ko,     "ko",     "\xED\x95\x9C\xEA\xB5\xAD\xEC\x96\xB4"},
        {AppLang::Es,     "es",     "Espa\xC3\xB1ol"},
        {AppLang::Fr,     "fr",     "Fran\xC3\xA7" "ais"},
        {AppLang::De,     "de",     "Deutsch"},
        {AppLang::Pt,     "pt",     "Portugu\xC3\xAAs"},
        {AppLang::Ru,     "ru",     "\xD0\xA0\xD1\x83\xD1\x81\xD1\x81\xD0\xBA\xD0\xB8\xD0\xB9"},
    };
    return list;
}

inline AppLang langFromCode(const std::string& code) {
    for (const auto& m : allLanguages()) {
        if (code == m.code) return m.lang;
    }
    return AppLang::System;
}

inline const char* codeFromLang(AppLang l) {
    for (const auto& m : allLanguages()) {
        if (m.lang == l) return m.code;
    }
    return "system";
}

inline AppLang resolveLocaleName(const std::string& rawLocale) {
    std::string s;
    for (char c : rawLocale) s.push_back((c >= 'A' && c <= 'Z') ? char(c - 'A' + 'a') : c);
    if (s.rfind("zh-hant", 0) == 0 || s.rfind("zh-tw", 0) == 0 || s.rfind("zh-hk", 0) == 0 || s.rfind("zh-mo", 0) == 0)
        return AppLang::ZhHant;
    if (s.rfind("zh", 0) == 0) return AppLang::Zh;
    if (s.rfind("ja", 0) == 0) return AppLang::Ja;
    if (s.rfind("ko", 0) == 0) return AppLang::Ko;
    if (s.rfind("es", 0) == 0) return AppLang::Es;
    if (s.rfind("fr", 0) == 0) return AppLang::Fr;
    if (s.rfind("de", 0) == 0) return AppLang::De;
    if (s.rfind("pt", 0) == 0) return AppLang::Pt;
    if (s.rfind("ru", 0) == 0) return AppLang::Ru;
    return AppLang::En;
}

inline const std::unordered_map<std::string, std::string>& langTable(AppLang lang) {
    static const std::unordered_map<std::string, std::string> empty;
    static const std::unordered_map<std::string, std::string> zhHant = {
        {"Follow System", "跟隨系統"}, {"Test", "試聽"}, {"Stop", "停止"},
        {"Voice Engines", "語音引擎"}, {"Windows System Voice (Offline)", "Windows 系統語音（免費離線）"},
        {"Add Voice Engine", "新增語音引擎"}, {"Trigger Key", "觸發鍵"},
        {"Reading Speed", "朗讀語速"}, {"More Settings", "更多設定"}, {"Quit VoxTap", "結束 VoxTap"},
        {"‹ Back", "‹ 返回"}, {"Save", "儲存"}, {"Delete", "刪除"}, {"Get Key↗", "取得 Key↗"},
        {"Set Shortcut", "設定快捷鍵"}, {"Modifier Key", "修飾鍵"}, {"Key Side", "按鍵位置"},
        {"Either Side", "左右均可"}, {"Left Only", "僅左鍵"}, {"Right Only", "僅右鍵"},
        {"Click & press single key or shortcut…", "點擊此處按下單鍵或組合快捷鍵…"},
        {"Listening… press key or combo (Esc to cancel)", "正在監聽…請按單鍵或組合鍵（Esc 取消）"},
        {"Terminal & Clipboard", "終端機與剪貼簿接力"}, {"Fresh copy relay (Ctrl+C → tap in 8s)", "複製後 8 秒內按鍵直接朗讀"},
        {"Clipboard Key", "剪貼簿快捷鍵"}, {"Read text in brackets (skip [1])", "朗讀括號內文字（跳 [1] 角標）"},
        {"Skip URLs automatically", "自動跳過網址連結"}, {"Language", "語言"},
        {"Launch at Startup", "開機自動啟動"}, {"Debug Log", "執行日誌"}, {"Open Log…", "開啟日誌…"},
        {"About", "關於"}, {"Check Update", "檢查更新"}, {"Up to Date ✓", "已是最新 ✓"},
        {"Website↗", "官網↗"}, {"Select text, then press {0} to read aloud.", "用法：選取文字後按 {0} 朗讀（再按停止）"},
        {"Edit Engine", "編輯引擎"}, {"Name", "名稱"}, {"API Key", "API 金鑰"}, {"Endpoint URL", "介面位址"},
        {"Model", "模型"}, {"Voice", "音色"}, {"Voice ID", "音色 ID"}, {"Command", "命令"},
        {"↻ Sync Voices", "↻ 同步音色"}, {"↻ Probe", "↻ 探測"}, {"Custom Local Command Pipe", "自訂本機命令管道"},
    };
    static const std::unordered_map<std::string, std::string> ja = {
        {"Follow System", "システムに従う"}, {"Test", "試聴"}, {"Stop", "停止"},
        {"Voice Engines", "音声エンジン"}, {"Windows System Voice (Offline)", "Windows システム音声（無料オフライン）"},
        {"Add Voice Engine", "音声エンジンを追加"}, {"Trigger Key", "トリガーキー"},
        {"Reading Speed", "読み上げ速度"}, {"More Settings", "詳細設定"}, {"Quit VoxTap", "VoxTap を終了"},
        {"‹ Back", "‹ 戻る"}, {"Save", "保存"}, {"Delete", "削除"}, {"Get Key↗", "キー取得↗"},
        {"Set Shortcut", "ショートカット設定"}, {"Modifier Key", "修飾キー"}, {"Key Side", "キー位置"},
        {"Either Side", "左右どちらも"}, {"Left Only", "左のみ"}, {"Right Only", "右のみ"},
        {"Click & press single key or shortcut…", "クリックして単キーまたはショートカットを入力…"},
        {"Listening… press key or combo (Esc to cancel)", "入力待ち…（Esc でキャンセル）"},
        {"Terminal & Clipboard", "端末とクリップボード連携"}, {"Fresh copy relay (Ctrl+C → tap in 8s)", "コピー後 8 秒以内のキー押下で読み上げ"},
        {"Clipboard Key", "クリップボードキー"}, {"Read text in brackets (skip [1])", "括弧内を読み上げ（[1] を除外）"},
        {"Skip URLs automatically", "URL を自動的にスキップ"}, {"Language", "言語"},
        {"Launch at Startup", "起動時に自動実行"}, {"Debug Log", "動作ログ"}, {"Open Log…", "ログを開く…"},
        {"About", "バージョン情報"}, {"Check Update", "アップデート確認"}, {"Up to Date ✓", "最新です ✓"},
        {"Website↗", "公式サイト↗"}, {"Select text, then press {0} to read aloud.", "テキストを選択して {0} で読み上げ"},
        {"Edit Engine", "エンジン編集"}, {"Name", "名前"}, {"API Key", "API キー"}, {"Endpoint URL", "エンドポイント"},
        {"Model", "モデル"}, {"Voice", "音声"}, {"Voice ID", "音声 ID"}, {"Command", "コマンド"},
        {"↻ Sync Voices", "↻ 音声同期"}, {"↻ Probe", "↻ 検出"}, {"Custom Local Command Pipe", "カスタムローカルコマンド"},
    };
    static const std::unordered_map<std::string, std::string> ko = {
        {"Follow System", "시스템 언어 따르기"}, {"Test", "미리 듣기"}, {"Stop", "정지"},
        {"Voice Engines", "음성 엔진"}, {"Windows System Voice (Offline)", "Windows 시스템 음성 (무료 오프라인)"},
        {"Add Voice Engine", "음성 엔진 추가"}, {"Trigger Key", "트리거 키"},
        {"Reading Speed", "읽기 속도"}, {"More Settings", "추가 설정"}, {"Quit VoxTap", "VoxTap 종료"},
        {"‹ Back", "‹ 뒤로"}, {"Save", "저장"}, {"Delete", "삭제"}, {"Get Key↗", "키 받기↗"},
        {"Set Shortcut", "단축키 설정"}, {"Modifier Key", "보조 키"}, {"Key Side", "키 위치"},
        {"Either Side", "양쪽 모두"}, {"Left Only", "왼쪽만"}, {"Right Only", "오른쪽만"},
        {"Click & press single key or shortcut…", "클릭 후 단일 키 또는 단축키를 누르세요…"},
        {"Listening… press key or combo (Esc to cancel)", "입력 대기 중… (Esc로 취소)"},
        {"Terminal & Clipboard", "터미널 및 클립보드 연동"}, {"Fresh copy relay (Ctrl+C → tap in 8s)", "복사 후 8초 내 키를 눌러 바로 읽기"},
        {"Clipboard Key", "클립보드 단축키"}, {"Read text in brackets (skip [1])", "괄호 안 텍스트 읽기 ([1] 제외)"},
        {"Skip URLs automatically", "URL 자동 건너뛰기"}, {"Language", "언어"},
        {"Launch at Startup", "시작 시 자동 실행"}, {"Debug Log", "로그"}, {"Open Log…", "로그 열기…"},
        {"About", "정보"}, {"Check Update", "업데이트 확인"}, {"Up to Date ✓", "최신 버전 ✓"},
        {"Website↗", "웹사이트↗"}, {"Select text, then press {0} to read aloud.", "텍스트 선택 후 {0}을(를) 눌러 읽기"},
        {"Edit Engine", "엔진 편집"}, {"Name", "이름"}, {"API Key", "API 키"}, {"Endpoint URL", "엔드포인트"},
        {"Model", "모델"}, {"Voice", "음성"}, {"Voice ID", "음성 ID"}, {"Command", "명령어"},
        {"↻ Sync Voices", "↻ 음성 동기화"}, {"↻ Probe", "↻ 탐색"}, {"Custom Local Command Pipe", "사용자 지정 로컬 명령 파이프"},
    };
    static const std::unordered_map<std::string, std::string> es = {
        {"Follow System", "Seguir al sistema"}, {"Test", "Probar"}, {"Stop", "Detener"},
        {"Voice Engines", "Motores de voz"}, {"Windows System Voice (Offline)", "Voz del sistema Windows (Sin conexión)"},
        {"Add Voice Engine", "Añadir motor de voz"}, {"Trigger Key", "Tecla de disparo"},
        {"Reading Speed", "Velocidad"}, {"More Settings", "Más ajustes"}, {"Quit VoxTap", "Salir de VoxTap"},
        {"‹ Back", "‹ Atrás"}, {"Save", "Guardar"}, {"Delete", "Eliminar"}, {"Get Key↗", "Obtener Key↗"},
        {"Set Shortcut", "Definir atajo"}, {"Modifier Key", "Tecla modificadora"}, {"Key Side", "Lado de tecla"},
        {"Either Side", "Ambos lados"}, {"Left Only", "Solo izquierda"}, {"Right Only", "Solo derecha"},
        {"Language", "Idioma"}, {"Launch at Startup", "Iniciar al arrancar"}, {"About", "Acerca de"},
        {"Check Update", "Buscar actualización"}, {"Up to Date ✓", "Actualizado ✓"}, {"Website↗", "Sitio web↗"},
        {"Edit Engine", "Editar motor"}, {"Name", "Nombre"}, {"API Key", "Clave API"}, {"Endpoint URL", "URL"},
        {"Model", "Modelo"}, {"Voice", "Voz"}, {"Voice ID", "ID de voz"}, {"Command", "Comando"},
        {"↻ Sync Voices", "↻ Sincronizar"}, {"↻ Probe", "↻ Detectar"}, {"Custom Local Command Pipe", "Comando local personalizado"},
    };
    static const std::unordered_map<std::string, std::string> fr = {
        {"Follow System", "Suivre le système"}, {"Test", "Tester"}, {"Stop", "Arrêter"},
        {"Voice Engines", "Moteurs vocaux"}, {"Windows System Voice (Offline)", "Voix système Windows (Hors ligne)"},
        {"Add Voice Engine", "Ajouter un moteur"}, {"Trigger Key", "Touche d'accès"},
        {"Reading Speed", "Vitesse"}, {"More Settings", "Plus de réglages"}, {"Quit VoxTap", "Quitter VoxTap"},
        {"‹ Back", "‹ Retour"}, {"Save", "Enregistrer"}, {"Delete", "Supprimer"}, {"Get Key↗", "Obtenir clé↗"},
        {"Set Shortcut", "Raccourci"}, {"Modifier Key", "Modificateur"}, {"Key Side", "Côté"},
        {"Either Side", "Les deux"}, {"Left Only", "Gauche"}, {"Right Only", "Droite"},
        {"Language", "Langue"}, {"Launch at Startup", "Lancer au démarrage"}, {"About", "À propos"},
        {"Check Update", "Vérifier MàJ"}, {"Up to Date ✓", "À jour ✓"}, {"Website↗", "Site web↗"},
        {"Edit Engine", "Modifier moteur"}, {"Name", "Nom"}, {"API Key", "Clé API"}, {"Endpoint URL", "URL"},
        {"Model", "Modèle"}, {"Voice", "Voix"}, {"Voice ID", "ID voix"}, {"Command", "Commande"},
        {"↻ Sync Voices", "↻ Synchroniser"}, {"↻ Probe", "↻ Détecter"}, {"Custom Local Command Pipe", "Commande locale personnalisée"},
    };
    static const std::unordered_map<std::string, std::string> de = {
        {"Follow System", "Systemsprache"}, {"Test", "Testen"}, {"Stop", "Stopp"},
        {"Voice Engines", "Stimmen-Engines"}, {"Windows System Voice (Offline)", "Windows-Systemstimme (Offline)"},
        {"Add Voice Engine", "Engine hinzufügen"}, {"Trigger Key", "Auslösetaste"},
        {"Reading Speed", "Lesegeschwindigkeit"}, {"More Settings", "Weitere Einstellungen"}, {"Quit VoxTap", "VoxTap beenden"},
        {"‹ Back", "‹ Zurück"}, {"Save", "Speichern"}, {"Delete", "Löschen"}, {"Get Key↗", "Key holen↗"},
        {"Set Shortcut", "Kurzbefehl"}, {"Modifier Key", "Sondertaste"}, {"Key Side", "Tastenseite"},
        {"Either Side", "Beide Seiten"}, {"Left Only", "Nur links"}, {"Right Only", "Nur rechts"},
        {"Language", "Sprache"}, {"Launch at Startup", "Bei Anmeldung starten"}, {"About", "Über"},
        {"Check Update", "Prüfen"}, {"Up to Date ✓", "Aktuell ✓"}, {"Website↗", "Website↗"},
        {"Edit Engine", "Engine bearbeiten"}, {"Name", "Name"}, {"API Key", "API-Schlüssel"}, {"Endpoint URL", "Endpunkt-URL"},
        {"Model", "Modell"}, {"Voice", "Stimme"}, {"Voice ID", "Stimmen-ID"}, {"Command", "Befehl"},
        {"↻ Sync Voices", "↻ Synchronisieren"}, {"↻ Probe", "↻ Erkennen"}, {"Custom Local Command Pipe", "Eigener lokaler Befehl"},
    };
    static const std::unordered_map<std::string, std::string> pt = {
        {"Follow System", "Seguir o sistema"}, {"Test", "Testar"}, {"Stop", "Parar"},
        {"Voice Engines", "Motores de voz"}, {"Windows System Voice (Offline)", "Voz do sistema Windows (Offline)"},
        {"Add Voice Engine", "Adicionar motor"}, {"Trigger Key", "Tecla de atalho"},
        {"Reading Speed", "Velocidade"}, {"More Settings", "Mais configurações"}, {"Quit VoxTap", "Sair do VoxTap"},
        {"‹ Back", "‹ Voltar"}, {"Save", "Salvar"}, {"Delete", "Excluir"}, {"Get Key↗", "Obter Key↗"},
        {"Set Shortcut", "Definir atalho"}, {"Modifier Key", "Modificador"}, {"Key Side", "Lado da tecla"},
        {"Either Side", "Ambos os lados"}, {"Left Only", "Esquerda"}, {"Right Only", "Direita"},
        {"Language", "Idioma"}, {"Launch at Startup", "Iniciar com Windows"}, {"About", "Sobre"},
        {"Check Update", "Atualizar"}, {"Up to Date ✓", "Atualizado ✓"}, {"Website↗", "Site↗"},
        {"Edit Engine", "Editar motor"}, {"Name", "Nome"}, {"API Key", "Chave API"}, {"Endpoint URL", "URL"},
        {"Model", "Modelo"}, {"Voice", "Voz"}, {"Voice ID", "ID da voz"}, {"Command", "Comando"},
        {"↻ Sync Voices", "↻ Sincronizar"}, {"↻ Probe", "↻ Detectar"}, {"Custom Local Command Pipe", "Comando local personalizado"},
    };
    static const std::unordered_map<std::string, std::string> ru = {
        {"Follow System", "Как в системе"}, {"Test", "Тест"}, {"Stop", "Стоп"},
        {"Voice Engines", "Голосовые движки"}, {"Windows System Voice (Offline)", "Системный голос Windows (Офлайн)"},
        {"Add Voice Engine", "Добавить движок"}, {"Trigger Key", "Клавиша запуска"},
        {"Reading Speed", "Скорость чтения"}, {"More Settings", "Ещё настройки"}, {"Quit VoxTap", "Выйти из VoxTap"},
        {"‹ Back", "‹ Назад"}, {"Save", "Сохр."}, {"Delete", "Удалить"}, {"Get Key↗", "Ключ↗"},
        {"Set Shortcut", "Задать сочетание"}, {"Modifier Key", "Модификатор"}, {"Key Side", "Сторона"},
        {"Either Side", "Любая"}, {"Left Only", "Левая"}, {"Right Only", "Правая"},
        {"Language", "Язык"}, {"Launch at Startup", "Запуск при входе"}, {"About", "О программе"},
        {"Check Update", "Обновить"}, {"Up to Date ✓", "Актуально ✓"}, {"Website↗", "Сайт↗"},
        {"Edit Engine", "Редактировать"}, {"Name", "Название"}, {"API Key", "API-ключ"}, {"Endpoint URL", "URL"},
        {"Model", "Модель"}, {"Voice", "Голос"}, {"Voice ID", "ID голоса"}, {"Command", "Команда"},
        {"↻ Sync Voices", "↻ Синхр."}, {"↻ Probe", "↻ Найти"}, {"Custom Local Command Pipe", "Локальная команда (Pipe)"},
    };
    switch (lang) {
        case AppLang::ZhHant: return zhHant;
        case AppLang::Ja:     return ja;
        case AppLang::Ko:     return ko;
        case AppLang::Es:     return es;
        case AppLang::Fr:     return fr;
        case AppLang::De:     return de;
        case AppLang::Pt:     return pt;
        case AppLang::Ru:     return ru;
        default:              return empty;
    }
}

struct VoicePreset {
    const char* id;
    const char* label;
};

inline const std::vector<VoicePreset>& grokVoices() {
    static const std::vector<VoicePreset> v = {
        {"eve", "Eve (Energetic · Female)"},
        {"ara", "Ara (Warm · Female)"},
        {"rex", "Rex (Confident · Male)"},
        {"sal", "Sal (Smooth · Neutral)"},
        {"leo", "Leo (Authoritative · Male)"},
    };
    return v;
}

inline const std::vector<VoicePreset>& openaiVoices() {
    static const std::vector<VoicePreset> v = {
        {"coral", "coral (Warm · Female)"},
        {"alloy", "alloy (Balanced · Neutral)"},
        {"ash", "ash (Clear · Male)"},
        {"ballad", "ballad (Expressive · Female)"},
        {"echo", "echo (Deep · Male)"},
        {"fable", "fable (British · Neutral)"},
        {"nova", "nova (Bright · Female)"},
        {"onyx", "onyx (Authoritative · Male)"},
        {"sage", "sage (Calm · Female)"},
        {"shimmer", "shimmer (Soft · Female)"},
        {"verse", "verse (Natural · Male)"},
        {"zf_xiaobei", "zf_xiaobei (Kokoro · CN Female)"},
        {"zm_yunxi", "zm_yunxi (Kokoro · CN Male)"},
        {"af_heart", "af_heart (Kokoro · EN Female)"},
    };
    return v;
}

inline const std::vector<VoicePreset>& geminiVoices() {
    static const std::vector<VoicePreset> v = {
        {"Kore", "Kore (Firm · Female)"},
        {"Aoede", "Aoede (Breezy · Female)"},
        {"Leda", "Leda (Youthful · Female)"},
        {"Zephyr", "Zephyr (Bright · Female)"},
        {"Puck", "Puck (Upbeat · Male)"},
        {"Charon", "Charon (Informative · Male)"},
        {"Fenrir", "Fenrir (Excitable · Male)"},
        {"Orus", "Orus (Firm · Male)"},
        {"Autonoe", "Autonoe (Bright · Female)"},
        {"Callirrhoe", "Callirrhoe (Easygoing · Female)"},
        {"Despina", "Despina (Smooth · Female)"},
        {"Erinome", "Erinome (Clear · Female)"},
        {"Gacrux", "Gacrux (Mature · Female)"},
        {"Laomedeia", "Laomedeia (Upbeat · Female)"},
        {"Pulcherrima", "Pulcherrima (Forward · Female)"},
        {"Sulafat", "Sulafat (Warm · Female)"},
        {"Vindemiatrix", "Vindemiatrix (Gentle · Female)"},
        {"Achernar", "Achernar (Soft · Female)"},
        {"Achird", "Achird (Friendly · Male)"},
        {"Algenib", "Algenib (Gravelly · Male)"},
        {"Algieba", "Algieba (Smooth · Male)"},
        {"Alnilam", "Alnilam (Firm · Male)"},
        {"Enceladus", "Enceladus (Breathy · Male)"},
        {"Iapetus", "Iapetus (Clear · Male)"},
        {"Rasalgethi", "Rasalgethi (Informative · Male)"},
        {"Sadachbia", "Sadachbia (Lively · Male)"},
        {"Sadaltager", "Sadaltager (Knowledgeable · Male)"},
        {"Schedar", "Schedar (Even · Male)"},
        {"Umbriel", "Umbriel (Easygoing · Male)"},
        {"Zubenelgenubi", "Zubenelgenubi (Casual · Male)"},
    };
    return v;
}

inline const std::vector<VoicePreset>& volcV3Voices() {
    static const std::vector<VoicePreset> v = {
        {"multi_female_xiaohe_taiwan_v3_uranus_bigtts", "小何 3.0 · 女声"},
        {"multi_female_tuanzi_v3_uranus_bigtts", "团子 3.0 · 女声"},
        {"multi_female_wenroushunv_v3_uranus_bigtts", "温柔淑女 3.0 · 女声"},
        {"multi_female_wenrouxiaoya_v3_uranus_bigtts", "温柔小雅 3.0 · 女声"},
        {"multi_female_zhixingnv_v3_uranus_bigtts", "知性女声 3.0 · 女声"},
        {"multi_male_m191_v3_uranus_bigtts", "云舟 3.0 · 男声"},
        {"multi_male_taocheng_v3_uranus_bigtts", "小天 3.0 · 男声"},
        {"multi_male_youyoujunzi_v3_uranus_bigtts", "悠悠君子 3.0 · 男声"},
        {"multi_male_yangguangqingnian_v3_uranus_bigtts", "阳光青年 3.0 · 男声"},
        {"multi_male_qingcang_v3_uranus_bigtts", "擎苍 3.0 · 男声"},
        {"multi_female_sarah_v3_uranus_bigtts", "Sarah 3.0 · EN Female"},
        {"multi_male_jamie_v3_uranus_bigtts", "Jamie 3.0 · EN Male"},
    };
    return v;
}

inline const std::vector<VoicePreset>& volcV2Voices() {
    static const std::vector<VoicePreset> v = {
        {"zh_female_tianmeitaozi_uranus_bigtts", "甜美桃子 2.0 · 女声"},
        {"zh_female_vv_uranus_bigtts", "Vivi 2.0 · 女声"},
        {"zh_female_xiaohe_uranus_bigtts", "小何 2.0 · 女声"},
        {"zh_female_tuanzi_uranus_bigtts", "团子 2.0 · 女声"},
        {"zh_female_wenroushunv_uranus_bigtts", "温柔淑女 2.0 · 女声"},
        {"zh_male_m191_uranus_bigtts", "云舟 2.0 · 男声"},
        {"zh_male_taocheng_uranus_bigtts", "小天 2.0 · 男声"},
        {"zh_male_yangguangqingnian_uranus_bigtts", "阳光青年 2.0 · 男声"},
        {"zh_male_qingcang_uranus_bigtts", "擎苍 2.0 · 男声"},
        {"en_female_dacey_uranus_bigtts", "Dacey 2.0 · EN Female"},
        {"en_male_tim_uranus_bigtts", "Tim 2.0 · EN Male"},
    };
    return v;
}

inline const std::vector<VoicePreset>& minimaxVoices() {
    static const std::vector<VoicePreset> v = {
        {"female-tianmei", "甜美女性 · 女声"},
        {"female-shaonv", "少女音色 · 女声"},
        {"female-yujie", "御姐音色 · 女声"},
        {"female-chengshu", "成熟女性 · 女声"},
        {"Chinese (Mandarin)_News_Anchor", "新闻女声 · 女声"},
        {"Chinese (Mandarin)_Warm_Bestie", "温暖闺蜜 · 女声"},
        {"male-qn-jingying", "精英青年 · 男声"},
        {"male-qn-qingse", "青涩青年 · 男声"},
        {"Chinese (Mandarin)_Reliable_Executive", "沉稳高管 · 男声"},
        {"Chinese (Mandarin)_Gentleman", "温润男声 · 男声"},
        {"English_Graceful_Lady", "Graceful Lady · EN"},
        {"English_Trustworthy_Man", "Trustworthy Man · EN"},
    };
    return v;
}

} // namespace voxtap
