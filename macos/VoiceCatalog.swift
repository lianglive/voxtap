// VoiceCatalog.swift — Official voice catalogs (Volcengine 3.0 & 2.0, Gemini, OpenAI, SiliconFlow, Local) + Live /v1/audio/voices & /v1/models auto-discovery.
// Zero third-party dependencies. MIT License.
import AppKit
import Foundation

enum VolcVersion: String, CaseIterable {
    case v3 = "doubao-seed-tts-3.0"
    case v2 = "seed-tts-2.0"

    var shortTitle: String { L(self == .v3 ? "Doubao 3.0" : "Doubao 2.0", self == .v3 ? "豆包语音 3.0" : "豆包语音 2.0") }
    var baseDefaultName: String { L(self == .v3 ? "Doubao 3.0" : "Doubao 2.0", self == .v3 ? "豆包 3.0" : "豆包 2.0") }
    var defaultVoiceId: String {
        self == .v3 ? "multi_female_xiaohe_taiwan_v3_uranus_bigtts" : "zh_female_tianmeitaozi_uranus_bigtts"
    }
    static func from(model: String, voice: String) -> VolcVersion {
        let m = model.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let v = voice.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if m == "seed-tts-2.0" { return .v2 }
        if m == "doubao-seed-tts-3.0" || m == "seed-tts-3.0" {
            if !v.isEmpty && !v.contains("_v3_") && (v.hasPrefix("zh_") || v.hasPrefix("icl_uranus_") || v.hasPrefix("en_")) { return .v2 }
            return .v3
        }
        if v.contains("_v3_") { return .v3 }
        if !v.isEmpty && (v.contains("_uranus_bigtts") || v.hasPrefix("icl_uranus_")) { return .v2 }
        return .v3
    }
}

struct VoiceOption: Equatable {
    let id: String
    let name: String
    let gender: String
    let category: String
    let tag: String
    var displayLabel: String {
        if L10n.isChinese {
            let g = gender.isEmpty ? "" : " · \(gender)声"
            let t = tag.isEmpty ? "" : "（\(tag)）"
            return "\(name)\(g)\(t)"
        }
        let g = gender.isEmpty ? "" : " · \(L10n.gender(gender))"
        let t = tag.isEmpty ? "" : " (\(L10n.tag(tag)))"
        return "\(name)\(g)\(t)"
    }
}

enum VoiceCatalog {
    static let volcV3: [VoiceOption] = [
        VoiceOption(id: "multi_female_tuanzi_v3_uranus_bigtts", name: "团子 3.0", gender: "女", category: "中文女声", tag: "通用"),
        VoiceOption(id: "multi_male_taocheng_v3_uranus_bigtts", name: "小天 3.0", gender: "男", category: "中文男声", tag: "通用"),
        VoiceOption(id: "multi_male_m191_v3_uranus_bigtts", name: "云舟 3.0", gender: "男", category: "中文男声", tag: "通用"),
        VoiceOption(id: "multi_female_zhixingnv_v3_uranus_bigtts", name: "知性女声 3.0", gender: "女", category: "中文女声", tag: "通用"),
        VoiceOption(id: "multi_female_xinlingjitang_v3_uranus_bigtts", name: "心灵鸡汤 3.0", gender: "女", category: "中文女声", tag: "通用"),
        VoiceOption(id: "multi_male_jamie_v3_uranus_bigtts", name: "Jamie 3.0", gender: "男", category: "英语男声", tag: "美音"),
        VoiceOption(id: "multi_female_wenrouxiaoya_v3_uranus_bigtts", name: "温柔小雅 3.0", gender: "女", category: "中文女声", tag: "通用"),
        VoiceOption(id: "multi_male_youyoujunzi_v3_uranus_bigtts", name: "悠悠君子 3.0", gender: "男", category: "中文男声", tag: "通用"),
        VoiceOption(id: "multi_female_wenroushunv_v3_uranus_bigtts", name: "温柔淑女 3.0", gender: "女", category: "中文女声", tag: "通用"),
        VoiceOption(id: "multi_male_yangguangqingnian_v3_uranus_bigtts", name: "阳光青年 3.0", gender: "男", category: "中文男声", tag: "通用"),
        VoiceOption(id: "multi_female_kefunvsheng_v3_uranus_bigtts", name: "暖阳女声 3.0", gender: "女", category: "中文女声", tag: "客服"),
        VoiceOption(id: "multi_female_huoliyingxiao_nv_v3_uranus_bigtts", name: "活力小满 3.0", gender: "女", category: "中文女声", tag: "客服"),
        VoiceOption(id: "multi_female_wenroucuishou_lingling_v3_uranus_bigtts", name: "外呼凌凌 3.0", gender: "女", category: "中文女声", tag: "客服"),
        VoiceOption(id: "multi_female_jietingkefu_wanjun_v3_uranus_bigtts", name: "客服婉君 3.0", gender: "女", category: "中文女声", tag: "客服"),
        VoiceOption(id: "multi_female_yingxiaokefu_xiaonan_v3_uranus_bigtts", name: "营销小楠 3.0", gender: "女", category: "中文女声", tag: "客服"),
        VoiceOption(id: "multi_female_sarah_v3_uranus_bigtts", name: "Sarah 3.0", gender: "女", category: "英语女声", tag: "美音"),
        VoiceOption(id: "multi_female_wenrouzhishijieshuonv_v3_uranus_bigtts", name: "Megan 3.0", gender: "女", category: "英语女声", tag: "美音"),
        VoiceOption(id: "multi_female_scarlet_p1_v3_uranus_bigtts", name: "Scarlet 3.0", gender: "女", category: "英语女声", tag: "美音"),
        VoiceOption(id: "multi_female_lana_del_rey_parky_s_p1_v3_uranus_bigtts", name: "Ivy 3.0", gender: "女", category: "英语女声", tag: "美音"),
        VoiceOption(id: "multi_female_jenny_v3_uranus_bigtts", name: "Jenny 3.0", gender: "女", category: "英语女声", tag: "美音"),
        VoiceOption(id: "multi_female_yingyujiaoxue_v3_uranus_bigtts", name: "Tina老师 3.0", gender: "女", category: "中文女声", tag: "教学"),
        VoiceOption(id: "multi_female_zendaya_p1_v3_uranus_bigtts", name: "Zendaya 3.0", gender: "女", category: "英语女声", tag: "美音"),
        VoiceOption(id: "multi_female_myra_cmb_v3_uranus_bigtts", name: "Sunny 3.0", gender: "女", category: "英语女声", tag: "美音"),
        VoiceOption(id: "multi_female_myra_v3_uranus_bigtts", name: "Myra 3.0", gender: "女", category: "英语女声", tag: "美音"),
        VoiceOption(id: "multi_male_michael_kevin_v3_uranus_bigtts", name: "Michael_Kevin 3.0", gender: "男", category: "英语男声", tag: "美音"),
        VoiceOption(id: "multi_male_michael_v3_uranus_bigtts", name: "Hank 3.0", gender: "男", category: "英语男声", tag: "美音"),
        VoiceOption(id: "multi_female_mel_v3_uranus_bigtts", name: "Mel 3.0", gender: "女", category: "英语女声", tag: "美音"),
        VoiceOption(id: "multi_male_kevin_v3_uranus_bigtts", name: "Kevin 3.0", gender: "男", category: "英语男声", tag: "美音"),
        VoiceOption(id: "multi_male_josh_coery_v3_uranus_bigtts", name: "Josiah 3.0", gender: "男", category: "英语男声", tag: "美音"),
        VoiceOption(id: "multi_female_xiaoxue_v3_uranus_bigtts", name: "儿童绘本 3.0", gender: "女", category: "中文女声", tag: "有声阅读"),
        VoiceOption(id: "multi_male_xuanyijieshuo_v3_uranus_bigtts", name: "悬疑解说 3.0", gender: "男", category: "中文男声", tag: "有声阅读"),
        VoiceOption(id: "multi_female_shaoergushi_v3_uranus_bigtts", name: "少儿故事 3.0", gender: "女", category: "中文女声", tag: "有声阅读"),
        VoiceOption(id: "multi_male_shenyeboke_v3_uranus_bigtts", name: "深夜播客 3.0", gender: "男", category: "中文男声", tag: "有声阅读"),
        VoiceOption(id: "multi_male_qingcang_v3_uranus_bigtts", name: "擎苍 3.0", gender: "男", category: "中文男声", tag: "有声阅读"),
        VoiceOption(id: "multi_male_m208_v3_uranus_bigtts", name: "Levi 3.0", gender: "男", category: "英语男声", tag: "美音"),
        VoiceOption(id: "multi_male_audiobooknick_v3_uranus_bigtts", name: "Peter 3.0", gender: "男", category: "英语男声", tag: "美音"),
        VoiceOption(id: "multi_male_mpho_v3_uranus_bigtts", name: "Owen 3.0", gender: "男", category: "英语男声", tag: "美音"),
        VoiceOption(id: "multi_male_benukaudiobook_v3_uranus_bigtts", name: "Tobias 3.0", gender: "男", category: "英语男声", tag: "英音"),
        VoiceOption(id: "multi_male_marcus_v3_uranus_bigtts", name: "Marcus 3.0", gender: "男", category: "英语男声", tag: "美音"),
        VoiceOption(id: "multi_female_tvbnv_v3_uranus_bigtts", name: "TVB女声 3.0", gender: "女", category: "中文女声", tag: "视频配音"),
        VoiceOption(id: "multi_male_yizhipiannan_v3_uranus_bigtts", name: "译制片男 3.0", gender: "男", category: "中文男声", tag: "视频配音"),
        VoiceOption(id: "multi_female_qiaopinv_v3_uranus_bigtts", name: "俏皮女声 3.0", gender: "女", category: "中文女声", tag: "视频配音"),
        VoiceOption(id: "multi_male_sunwukong_v3_uranus_bigtts", name: "猴哥 3.0", gender: "男", category: "中文男声", tag: "视频配音"),
        VoiceOption(id: "multi_female_peiqi_v3_uranus_bigtts", name: "佩奇猪 3.0", gender: "女", category: "中文女声", tag: "视频配音"),
        VoiceOption(id: "multi_male_ruyayichen_v3_uranus_bigtts", name: "儒雅逸辰 3.0", gender: "男", category: "中文男声", tag: "视频配音"),
        VoiceOption(id: "multi_female_mizai_v3_uranus_bigtts", name: "黑猫侦探社咪仔 3.0", gender: "女", category: "中文女声", tag: "视频配音"),
        VoiceOption(id: "multi_male_liangsangmengzai_v3_uranus_bigtts", name: "亮嗓萌仔 3.0", gender: "男", category: "中文男声", tag: "视频配音"),
        VoiceOption(id: "multi_female_liuchangnv_v3_uranus_bigtts", name: "流畅女声 3.0", gender: "女", category: "中文女声", tag: "视频配音"),
        VoiceOption(id: "multi_male_lanyinmianbao_v3_uranus_bigtts", name: "懒音绵宝 3.0", gender: "男", category: "中文男声", tag: "视频配音"),
        VoiceOption(id: "multi_female_chunribu_v3_uranus_bigtts", name: "春日部姐姐 3.0", gender: "女", category: "中文女声", tag: "陪聊"),
        VoiceOption(id: "multi_female_xiaohe_taiwan_v3_uranus_bigtts", name: "小何 3.0", gender: "女", category: "中文女声", tag: "陪聊"),
        VoiceOption(id: "multi_male_kailangdidi_v3_uranus_bigtts", name: "开朗弟弟 3.0", gender: "男", category: "中文男声", tag: "陪聊"),
        VoiceOption(id: "multi_male_tim_v3_uranus_bigtts", name: "Tim 3.0", gender: "男", category: "英语男声", tag: "美音"),
        VoiceOption(id: "multi_female_stokie_v3_uranus_bigtts", name: "Stokie 3.0", gender: "女", category: "英语女声", tag: "英音"),
        VoiceOption(id: "multi_female_lisa_v3_uranus_bigtts", name: "Lisa 3.0", gender: "女", category: "英语女声", tag: "美音"),
        VoiceOption(id: "multi_female_lisaamused_v3_uranus_bigtts", name: "Grace 3.0", gender: "女", category: "英语女声", tag: "美音"),
        VoiceOption(id: "multi_female_dacey_v3_uranus_bigtts", name: "Dacey 3.0", gender: "女", category: "英语女声", tag: "美音"),
        VoiceOption(id: "multi_male_emompho_v3_uranus_bigtts", name: "Mpho 3.0", gender: "男", category: "英语男声", tag: "美音"),
        VoiceOption(id: "multi_female_emosarah_v3_uranus_bigtts", name: "Naomi 3.0", gender: "女", category: "英语女声", tag: "美音"),
        VoiceOption(id: "multi_female_changshadialectfemalevoicedb_1_v3_uranus_bigtts", name: "长沙小湘 3.0", gender: "女", category: "中文方言与趣味", tag: "长沙话"),
        VoiceOption(id: "multi_male_cantonesemalevoicedb_3_v3_uranus_bigtts", name: "粤语小滨 3.0", gender: "男", category: "中文方言与趣味", tag: "粤语"),
        VoiceOption(id: "multi_female_henandialectfemalevoicedb_1_v3_uranus_bigtts", name: "豫州小妮 3.0", gender: "女", category: "中文方言与趣味", tag: "河南话"),
        VoiceOption(id: "multi_female_sichuandialectfemalevoicedb_3_v3_uranus_bigtts", name: "安逸川妹 3.0", gender: "女", category: "中文方言与趣味", tag: "四川话"),
        VoiceOption(id: "multi_female_cantonesefemalevoicedb_4_v3_uranus_bigtts", name: "粤语小洁 3.0", gender: "女", category: "中文方言与趣味", tag: "粤语"),
        VoiceOption(id: "multi_female_sharron_v3_uranus_bigtts", name: "Sharron 3.0", gender: "女", category: "英语女声", tag: "美音"),
        VoiceOption(id: "multi_male_motivational-coach_v3_uranus_bigtts", name: "Rory 3.0", gender: "男", category: "英语男声", tag: "美音"),
        VoiceOption(id: "multi_female_rachel_p1_v3_uranus_bigtts", name: "Rachel 3.0", gender: "女", category: "英语女声", tag: "美音"),
        VoiceOption(id: "multi_male_michael-mouse_v3_uranus_bigtts", name: "Chip 3.0", gender: "男", category: "英语男声", tag: "美音"),
        VoiceOption(id: "multi_male_joker_v3_uranus_bigtts", name: "Joker 3.0", gender: "男", category: "英语男声", tag: "美音"),
    ]

    static let volcV3FeaturedIds: [String] = [
        "multi_female_xiaohe_taiwan_v3_uranus_bigtts",
        "multi_female_tuanzi_v3_uranus_bigtts",
        "multi_female_wenroushunv_v3_uranus_bigtts",
        "multi_female_wenrouxiaoya_v3_uranus_bigtts",
        "multi_female_zhixingnv_v3_uranus_bigtts",
        "multi_male_m191_v3_uranus_bigtts",
        "multi_male_taocheng_v3_uranus_bigtts",
        "multi_male_youyoujunzi_v3_uranus_bigtts",
        "multi_male_yangguangqingnian_v3_uranus_bigtts",
        "multi_male_qingcang_v3_uranus_bigtts",
    ]

    static let volcV2: [VoiceOption] = [
        VoiceOption(id: "zh_female_tuanzi_uranus_bigtts", name: "团子 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "通用"),
        VoiceOption(id: "zh_female_vv_uranus_bigtts", name: "Vivi 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "通用"),
        VoiceOption(id: "zh_female_xiaohe_uranus_bigtts", name: "小何 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "通用"),
        VoiceOption(id: "zh_male_m191_uranus_bigtts", name: "云舟 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "通用"),
        VoiceOption(id: "zh_male_taocheng_uranus_bigtts", name: "小天 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "通用"),
        VoiceOption(id: "zh_male_liufei_uranus_bigtts", name: "刘飞 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "通用"),
        VoiceOption(id: "zh_female_sophie_uranus_bigtts", name: "魅力苏菲 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "通用"),
        VoiceOption(id: "zh_female_qingxinnvsheng_uranus_bigtts", name: "清新女声 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "通用"),
        VoiceOption(id: "zh_female_cancan_uranus_bigtts", name: "知性灿灿 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "角色扮演"),
        VoiceOption(id: "zh_female_sajiaoxuemei_uranus_bigtts", name: "撒娇学妹 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "角色扮演"),
        VoiceOption(id: "zh_female_tianmeixiaoyuan_uranus_bigtts", name: "甜美小源 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "通用"),
        VoiceOption(id: "zh_female_tianmeitaozi_uranus_bigtts", name: "甜美桃子 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "通用"),
        VoiceOption(id: "zh_female_shuangkuaisisi_uranus_bigtts", name: "爽快思思 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "通用"),
        VoiceOption(id: "zh_female_peiqi_uranus_bigtts", name: "佩奇猪 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "视频配音"),
        VoiceOption(id: "zh_female_linjianvhai_uranus_bigtts", name: "邻家女孩 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "通用"),
        VoiceOption(id: "zh_male_shaonianzixin_uranus_bigtts", name: "少年梓辛 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "通用"),
        VoiceOption(id: "zh_male_sunwukong_uranus_bigtts", name: "猴哥 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "视频配音"),
        VoiceOption(id: "zh_female_yingyujiaoxue_uranus_bigtts", name: "Tina老师 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "教育"),
        VoiceOption(id: "zh_female_kefunvsheng_uranus_bigtts", name: "暖阳女声 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "客服"),
        VoiceOption(id: "zh_female_xiaoxue_uranus_bigtts", name: "儿童绘本 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "有声阅读"),
        VoiceOption(id: "zh_male_dayi_uranus_bigtts", name: "大壹 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "视频配音"),
        VoiceOption(id: "zh_female_mizai_uranus_bigtts", name: "黑猫侦探社咪仔 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "视频配音"),
        VoiceOption(id: "zh_female_jitangnv_uranus_bigtts", name: "鸡汤女 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "视频配音"),
        VoiceOption(id: "zh_female_meilinvyou_uranus_bigtts", name: "魅力女友 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "通用"),
        VoiceOption(id: "zh_female_liuchangnv_uranus_bigtts", name: "流畅女声 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "视频配音"),
        VoiceOption(id: "zh_male_ruyayichen_uranus_bigtts", name: "儒雅逸辰 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "视频配音"),
        VoiceOption(id: "en_male_tim_uranus_bigtts", name: "Tim", gender: "男", category: "英语男声", tag: "美音"),
        VoiceOption(id: "en_female_dacey_uranus_bigtts", name: "Dacey", gender: "女", category: "英语女声", tag: "美音"),
        VoiceOption(id: "en_female_stokie_uranus_bigtts", name: "Stokie", gender: "女", category: "英语女声", tag: "美音"),
        VoiceOption(id: "zh_female_wenroumama_uranus_bigtts", name: "温柔妈妈 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "通用"),
        VoiceOption(id: "zh_male_jieshuoxiaoming_uranus_bigtts", name: "解说小明 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "通用"),
        VoiceOption(id: "zh_female_tvbnv_uranus_bigtts", name: "TVB女声 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "通用"),
        VoiceOption(id: "zh_male_yizhipiannan_uranus_bigtts", name: "译制片男 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "通用"),
        VoiceOption(id: "zh_female_qiaopinv_uranus_bigtts", name: "俏皮女声 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "通用"),
        VoiceOption(id: "zh_female_zhishuaiyingzi_uranus_bigtts", name: "直率英子 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "角色扮演"),
        VoiceOption(id: "zh_male_linjiananhai_uranus_bigtts", name: "邻家男孩 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "通用"),
        VoiceOption(id: "zh_male_silang_uranus_bigtts", name: "四郎 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "角色扮演"),
        VoiceOption(id: "zh_male_ruyaqingnian_uranus_bigtts", name: "儒雅青年 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "通用"),
        VoiceOption(id: "zh_male_qingcang_uranus_bigtts", name: "擎苍 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "角色扮演"),
        VoiceOption(id: "zh_male_xionger_uranus_bigtts", name: "熊二 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "角色扮演"),
        VoiceOption(id: "zh_female_yingtaowanzi_uranus_bigtts", name: "樱桃丸子 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "角色扮演"),
        VoiceOption(id: "zh_male_wennuanahu_uranus_bigtts", name: "温暖阿虎 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "通用"),
        VoiceOption(id: "zh_male_naiqimengwa_uranus_bigtts", name: "奶气萌娃 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "通用"),
        VoiceOption(id: "zh_female_popo_uranus_bigtts", name: "婆婆 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "通用"),
        VoiceOption(id: "zh_female_gaolengyujie_uranus_bigtts", name: "高冷御姐 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "通用"),
        VoiceOption(id: "zh_male_aojiaobazong_uranus_bigtts", name: "傲娇霸总 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "通用"),
        VoiceOption(id: "zh_male_lanyinmianbao_uranus_bigtts", name: "懒音绵宝 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "角色扮演"),
        VoiceOption(id: "zh_male_fanjuanqingnian_uranus_bigtts", name: "反卷青年 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "通用"),
        VoiceOption(id: "zh_female_wenroushunv_uranus_bigtts", name: "温柔淑女 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "通用"),
        VoiceOption(id: "zh_female_gufengshaoyu_uranus_bigtts", name: "古风少御 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "角色扮演"),
        VoiceOption(id: "zh_male_huolixiaoge_uranus_bigtts", name: "活力小哥 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "通用"),
        VoiceOption(id: "zh_male_baqiqingshu_uranus_bigtts", name: "霸气青叔 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "有声阅读"),
        VoiceOption(id: "zh_male_xuanyijieshuo_uranus_bigtts", name: "悬疑解说 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "有声阅读"),
        VoiceOption(id: "zh_female_mengyatou_uranus_bigtts", name: "萌丫头 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "通用"),
        VoiceOption(id: "zh_female_tiexinnvsheng_uranus_bigtts", name: "贴心女声 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "通用"),
        VoiceOption(id: "zh_female_jitangmei_uranus_bigtts", name: "鸡汤妹妹 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "通用"),
        VoiceOption(id: "zh_male_cixingjieshuonan_uranus_bigtts", name: "磁性解说男声 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "通用"),
        VoiceOption(id: "zh_male_liangsangmengzai_uranus_bigtts", name: "亮嗓萌仔 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "通用"),
        VoiceOption(id: "zh_female_kailangjiejie_uranus_bigtts", name: "开朗姐姐 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "通用"),
        VoiceOption(id: "zh_male_gaolengchenwen_uranus_bigtts", name: "高冷沉稳 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "通用"),
        VoiceOption(id: "zh_male_shenyeboke_uranus_bigtts", name: "深夜播客 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "通用"),
        VoiceOption(id: "zh_male_lubanqihao_uranus_bigtts", name: "鲁班七号 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "角色扮演"),
        VoiceOption(id: "zh_female_jiaochuannv_uranus_bigtts", name: "娇喘女声 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "通用"),
        VoiceOption(id: "zh_female_linxiao_uranus_bigtts", name: "林潇 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "角色扮演"),
        VoiceOption(id: "zh_female_lingling_uranus_bigtts", name: "玲玲姐姐 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "角色扮演"),
        VoiceOption(id: "zh_female_chunribu_uranus_bigtts", name: "春日部姐姐 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "角色扮演"),
        VoiceOption(id: "zh_male_tangseng_uranus_bigtts", name: "唐僧 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "角色扮演"),
        VoiceOption(id: "zh_male_zhuangzhou_uranus_bigtts", name: "庄周 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "角色扮演"),
        VoiceOption(id: "zh_male_kailangdidi_uranus_bigtts", name: "开朗弟弟 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "通用"),
        VoiceOption(id: "zh_male_zhubajie_uranus_bigtts", name: "猪八戒 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "角色扮演"),
        VoiceOption(id: "zh_female_ganmaodianyin_uranus_bigtts", name: "感冒电音姐姐 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "角色扮演"),
        VoiceOption(id: "zh_female_chanmeinv_uranus_bigtts", name: "谄媚女声 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "通用"),
        VoiceOption(id: "zh_female_nvleishen_uranus_bigtts", name: "女雷神 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "角色扮演"),
        VoiceOption(id: "zh_female_qinqienv_uranus_bigtts", name: "亲切女声 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "通用"),
        VoiceOption(id: "zh_male_kuailexiaodong_uranus_bigtts", name: "快乐小东 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "通用"),
        VoiceOption(id: "zh_male_kailangxuezhang_uranus_bigtts", name: "开朗学长 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "通用"),
        VoiceOption(id: "zh_male_youyoujunzi_uranus_bigtts", name: "悠悠君子 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "通用"),
        VoiceOption(id: "zh_female_wenjingmaomao_uranus_bigtts", name: "文静毛毛 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "通用"),
        VoiceOption(id: "zh_female_zhixingnv_uranus_bigtts", name: "知性女声 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "通用"),
        VoiceOption(id: "zh_male_qingshuangnanda_uranus_bigtts", name: "清爽男大 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "通用"),
        VoiceOption(id: "zh_male_yuanboxiaoshu_uranus_bigtts", name: "渊博小叔 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "通用"),
        VoiceOption(id: "zh_male_yangguangqingnian_uranus_bigtts", name: "阳光青年 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "通用"),
        VoiceOption(id: "zh_female_qingchezizi_uranus_bigtts", name: "清澈梓梓 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "通用"),
        VoiceOption(id: "zh_female_tianmeiyueyue_uranus_bigtts", name: "甜美悦悦 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "通用"),
        VoiceOption(id: "zh_female_xinlingjitang_uranus_bigtts", name: "心灵鸡汤 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "通用"),
        VoiceOption(id: "zh_male_wenrouxiaoge_uranus_bigtts", name: "温柔小哥 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "通用"),
        VoiceOption(id: "zh_female_roumeinvyou_uranus_bigtts", name: "柔美女友 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "通用"),
        VoiceOption(id: "zh_male_dongfanghaoran_uranus_bigtts", name: "东方浩然 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "通用"),
        VoiceOption(id: "zh_female_wenrouxiaoya_uranus_bigtts", name: "温柔小雅 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "通用"),
        VoiceOption(id: "zh_male_tiancaitongsheng_uranus_bigtts", name: "天才童声 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "通用"),
        VoiceOption(id: "zh_female_wuzetian_uranus_bigtts", name: "武则天 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "角色扮演"),
        VoiceOption(id: "zh_female_gujie_uranus_bigtts", name: "顾姐 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "角色扮演"),
        VoiceOption(id: "zh_male_guanggaojieshuo_uranus_bigtts", name: "广告解说 2.0", gender: "男", category: "中文通用与有声 · 男声", tag: "通用"),
        VoiceOption(id: "zh_female_shaoergushi_uranus_bigtts", name: "少儿故事 2.0", gender: "女", category: "中文通用与有声 · 女声", tag: "有声阅读"),
        VoiceOption(id: "ICL_uranus_en_female_charlie_tob", name: "Charlie 2.0", gender: "女", category: "英语女声", tag: "美音"),
        VoiceOption(id: "ICL_uranus_en_male_ethan_tob", name: "Ethan 2.0", gender: "男", category: "英语男声", tag: "美音"),
        VoiceOption(id: "ICL_uranus_en_male_alastor_tob", name: "Alastor 2.0", gender: "男", category: "英语男声", tag: "英音"),
        VoiceOption(id: "ICL_uranus_en_male_chucky_tob", name: "Chucky 2.0", gender: "男", category: "英语男声", tag: "美音"),
        VoiceOption(id: "ICL_uranus_en_male_noah_tob", name: "Noah 2.0", gender: "男", category: "英语男声", tag: "美音"),
        VoiceOption(id: "ICL_uranus_en_male_jigsaw_tob", name: "Jigsaw 2.0", gender: "男", category: "英语男声", tag: "美音"),
        VoiceOption(id: "ICL_uranus_en_male_clown_man_tob", name: "Clown Man 2.0", gender: "男", category: "英语男声", tag: "美音"),
        VoiceOption(id: "ICL_uranus_en_male_cartoon_chef_tob", name: "Cartoon Chef 2.0", gender: "男", category: "英语男声", tag: "美音"),
        VoiceOption(id: "ICL_uranus_en_male_frosty_man_tob", name: "Frosty Man 2.0", gender: "男", category: "英语男声", tag: "美音"),
        VoiceOption(id: "ICL_uranus_en_male_the_grinch_tob", name: "The Grinch 2.0", gender: "男", category: "英语男声", tag: "美音"),
        VoiceOption(id: "ICL_uranus_en_male_kevin_mccallister_tob", name: "Kevin McCallister 2.0", gender: "男", category: "英语男声", tag: "美音"),
        VoiceOption(id: "ICL_uranus_en_male_michael_tob", name: "Michael 2.0", gender: "男", category: "英语男声", tag: "美音"),
        VoiceOption(id: "ICL_uranus_en_male_big_boogie_tob", name: "Big Boogie 2.0", gender: "男", category: "英语男声", tag: "美音"),
        VoiceOption(id: "ICL_uranus_en_male_xavier_tob", name: "Xavier 2.0", gender: "男", category: "英语男声", tag: "美音"),
        VoiceOption(id: "ICL_uranus_en_male_zayne_tob", name: "Zayne 2.0", gender: "男", category: "英语男声", tag: "美音"),
        VoiceOption(id: "ICL_uranus_zh_female_kefuwanjun_tob", name: "客服婉君 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_female_yingxiaokefu_v2_tob", name: "营销小楠 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_male_zhuanyefuwu_xiaodai_tob", name: "客服阿诚 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_female_cuishouxieshang_tob", name: "沉稳悠悠 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_male_cuishoutixing_dongbei_tob", name: "外呼阿明 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_female_kefuhuoliyingxiao_v1_tob", name: "活力小满 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_female_kefuyanlicuishou_v1_tob", name: "凌厉霜霜 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_female_guwenzhuanhua_4vo_v1_tob", name: "客服书涵 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_female_aojiaonvyou_tob", name: "傲娇女友 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_female_aomanjiaosheng_tob", name: "傲慢娇声 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_female_xiemeinvwang_tob", name: "邪魅女王 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_female_bingjiaojiejie_tob", name: "病娇姐姐 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_female_bingjiaomengmei_tob", name: "病娇萌妹 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_female_bingruoshaonv_tob", name: "病弱少女 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_female_chengshuwenrou_tob", name: "成熟温柔 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_female_chengshujiejie_tob", name: "成熟姐姐 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_female_chunzhenshaonv_tob", name: "纯真少女 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_female_chunchenvsheng_tob", name: "纯澈女生 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "通用"),
        VoiceOption(id: "ICL_uranus_zh_female_wumeikeren_tob", name: "妩媚可人 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_female_guaiqiaokeer_tob", name: "乖巧可儿 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_female_heainainai_tob", name: "和蔼奶奶 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "视频配音"),
        VoiceOption(id: "ICL_uranus_zh_female_huopodiaoman_tob", name: "活泼刁蛮 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_female_huoponvhai_tob", name: "活泼女孩 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_female_jiaohannvwang_tob", name: "娇憨女王 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_female_jiaoruoluoli_tob", name: "娇弱萝莉 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_female_jiaxiaozi_tob", name: "假小子 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_female_jinglingxiangdao_tob", name: "精灵向导 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_female_kailangtingting_tob", name: "开朗婷婷 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_female_kefunvshengwenhecuishou_tob", name: "外呼凌凌 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_female_kaixinxiaohong_tob", name: "开心小鸿 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_female_keainvsheng_tob", name: "可爱女生 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_female_lingdongxinxin_tob", name: "灵动欣欣 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_female_linjuayi_tob", name: "邻居阿姨 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "视频配音"),
        VoiceOption(id: "ICL_uranus_zh_female_tianmeijiaoqiao_tob", name: "甜美娇俏 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_female_qinglenggaoya_tob", name: "清冷高雅 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_female_lixingyuanzi_tob", name: "理性圆子 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_female_xingganmeihuo_tob", name: "性感魅惑 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_female_nuanxinqianqian_tob", name: "暖心茜茜 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_female_nuanxinxuejie_tob", name: "暖心学姐 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_female_qingtianmeimei_tob", name: "清甜莓莓 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_female_qingtiantaotao_tob", name: "清甜桃桃 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_female_qingxixiaoxue_tob", name: "清晰小雪 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_female_qingxinshaonv_tob", name: "倾心少女 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "视频配音"),
        VoiceOption(id: "ICL_uranus_zh_female_rouguhunshi_tob", name: "柔骨魂师 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_female_ruanmengtangtang_tob", name: "软萌糖糖 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_female_ruanmengtuanzi_tob", name: "软萌团子 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_female_tianmeihuopo_tob", name: "甜美活泼 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_female_tianmeixiaoju_tob", name: "甜美小橘 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_female_tianmeixiaoyu_tob", name: "甜美小雨 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_female_tiaopigongzhu_tob", name: "调皮公主 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_female_tiexinnvyou_tob", name: "贴心女友 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_female_wenrounvshen_tob", name: "温柔女神 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "通用"),
        VoiceOption(id: "ICL_uranus_zh_female_wenrouwenya_tob", name: "温柔文雅 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "通用"),
        VoiceOption(id: "ICL_uranus_zh_female_zhixinjiejie_tob", name: "知心姐姐 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "通用"),
        VoiceOption(id: "ICL_uranus_zh_female_wumeiyujie_tob", name: "妩媚御姐 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_female_yuanqitianmei_tob", name: "元气甜妹 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "通用"),
        VoiceOption(id: "ICL_uranus_zh_female_xiemeiyujie_tob", name: "邪魅御姐 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_female_xingganyujie_tob", name: "性感御姐 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_female_xiuliqianqian_tob", name: "秀丽倩倩 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_female_tiexinguimi_tob", name: "贴心闺蜜 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "通用"),
        VoiceOption(id: "ICL_uranus_zh_female_tiexinmeimei_tob", name: "贴心妹妹 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "通用"),
        VoiceOption(id: "ICL_uranus_zh_female_wenroubaiyueguang_tob", name: "温柔白月光 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "通用"),
        VoiceOption(id: "ICL_uranus_zh_female_chuliannvyou_tob", name: "初恋女友 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "通用"),
        VoiceOption(id: "ICL_uranus_zh_female_zhixingwenwan_tob", name: "知性温婉 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "通用"),
        VoiceOption(id: "ICL_uranus_zh_male_aoqilingren_tob", name: "傲气凌人 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_anrenqinzhu_tob", name: "黯刃秦主 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_aojiaogongzi_tob", name: "傲娇公子 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_aojiaojingying_tob", name: "傲娇精英 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_aomanqingnian_tob", name: "傲慢青年 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_aomanshaoye_tob", name: "傲慢少爷 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_zhenbiandiyu_tob", name: "枕边低语 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_badaoshaoye_tob", name: "霸道少爷 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_badaozongcai_tob", name: "霸道总裁 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_bingjiaobailian_tob", name: "病娇白莲 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_bingjiaodidi_tob", name: "病娇弟弟 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_bingjiaogege_tob", name: "病娇哥哥 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_bingjiaonanyou_tob", name: "病娇男友 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_bingjiaoshaonian_tob", name: "病娇少年 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_bingruogongzi_tob", name: "病弱公子 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_bingruoshaonian_tob", name: "病弱少年 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_bujiqingnian_tob", name: "不羁青年 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_chunhoudiyin_tob", name: "醇厚低音 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "视频配音"),
        VoiceOption(id: "ICL_uranus_zh_male_paoxiaoxiaoge_tob", name: "咆哮小哥 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "视频配音"),
        VoiceOption(id: "ICL_uranus_zh_male_yangyang_tob", name: "炀炀 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "通用"),
        VoiceOption(id: "ICL_uranus_zh_male_chanruoshaoye_tob", name: "孱弱少爷 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_chengshuzongcai_tob", name: "成熟总裁 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_chenwenmingzai_tob", name: "沉稳明仔 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_male_qingyisugan_tob", name: "清逸苏感 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_chunzhenxuedi_tob", name: "纯真学弟 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_cixingnansang_tob", name: "磁性男嗓 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_cujingnansheng_tob", name: "醋精男生 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_cujingnanyou_tob", name: "醋精男友 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_diyinchenyu_tob", name: "低音沉郁 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_fengfashaonian_tob", name: "风发少年 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_ruyagongzi_tob", name: "儒雅公子 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "有声阅读"),
        VoiceOption(id: "ICL_uranus_zh_male_fuheigongzi_tob", name: "腹黑公子 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_ganjingshaonian_tob", name: "干净少年 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_gaolengzongcai_tob", name: "高冷总裁 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_guaogongzi_tob", name: "孤傲公子 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_gugaogongzi_tob", name: "孤高公子 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_guiyishenmi_tob", name: "诡异神秘 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_guzhibingjiao_tob", name: "固执病娇 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_hanhoudunshi_tob", name: "憨厚敦实 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_huoliqingnian_tob", name: "活力青年 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_huoponanyou_tob", name: "活泼男友 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_huoposhuanglang_tob", name: "活泼爽朗 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "通用"),
        VoiceOption(id: "ICL_uranus_zh_male_huzishushu_tob", name: "胡子叔叔 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_jijiazhineng_tob", name: "机甲智能 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_jingyingqingnian_tob", name: "精英青年 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_junyigongzi_tob", name: "俊逸公子 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_kailangqingkuai_tob", name: "开朗轻快 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "通用"),
        VoiceOption(id: "ICL_uranus_zh_male_kailangqingnian_tob", name: "开朗青年 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_lanyincaohunshi_tob", name: "蓝银草魂师 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_lengaozongcai_tob", name: "冷傲总裁 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_lengdanshuli_tob", name: "冷淡疏离 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_lengjungaozhi_tob", name: "冷峻高智 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_lengjunshangsi_tob", name: "冷峻上司 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_lengkugege_tob", name: "冷酷哥哥 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "通用"),
        VoiceOption(id: "ICL_uranus_zh_male_lenglianxiongzhang_tob", name: "冷脸兄长 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_lenglianxueba_tob", name: "冷脸学霸 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_lengmonanyou_tob", name: "冷漠男友 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_lengmoxiongzhang_tob", name: "冷漠兄长 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_lingyunqingnian_tob", name: "凌云青年 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_qinglengjingui_tob", name: "清冷矜贵 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_lvchaxiaoge_tob", name: "绿茶小哥 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_mengdongqingnian_tob", name: "懵懂青年 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_menyoupingxiaoge_tob", name: "闷油瓶小哥 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_xiaozhangxiaoge_tob", name: "嚣张小哥 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_nianrennanyou_tob", name: "粘人男友 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_neiliancaijun_tob", name: "内敛才俊 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "有声阅读"),
        VoiceOption(id: "ICL_uranus_zh_male_nuanxintitie_tob", name: "暖心体贴 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "通用"),
        VoiceOption(id: "ICL_uranus_zh_male_pianpiangongzi_tob", name: "翩翩公子 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_chenwenyouya_tob", name: "沉稳优雅 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_qingsexiaosheng_tob", name: "青涩小生 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_qingseqingnian_tob", name: "青涩青年 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_qingshuangshaonian_tob", name: "清爽少年 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_qingxinbobo_tob", name: "清新波波 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_male_qinqieqingnian_tob", name: "亲切青年 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_qinqiexiaozhuo_tob", name: "亲切小卓 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_male_qinglangwenrun_tob", name: "清朗温润 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_rexueshaonian_tob", name: "热血少年 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_ruyacaijun_tob", name: "儒雅才俊 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_ruyajunzi_tob", name: "儒雅君子 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_ruyazongcai_tob", name: "儒雅总裁 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_sajiaonansheng_tob", name: "撒娇男生 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_sajiaonanyou_tob", name: "撒娇男友 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_sajiaonianren_tob", name: "撒娇粘人 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_satuoqingnian_tob", name: "洒脱青年 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_shaonianjiangjun_tob", name: "少年将军 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_shenchenzongcai_tob", name: "深沉总裁 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_jilingxiaohuo_tob", name: "机灵小伙 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "通用"),
        VoiceOption(id: "ICL_uranus_zh_male_shenmifashi_tob", name: "神秘法师 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_shuaizhenxiaohuo_tob", name: "率真小伙 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "通用"),
        VoiceOption(id: "ICL_uranus_zh_male_shuanglangxiaoyang_tob", name: "爽朗小阳 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_male_dichenqianquan_tob", name: "低沉缱绻 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_siwenqingnian_tob", name: "斯文青年 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_tianxinanyou_tob", name: "甜系男友 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_tiexinnanyou_tob", name: "贴心男友 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_wenrounantongzhuo_tob", name: "温柔男同桌 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_wenrounanyou_tob", name: "温柔男友 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_wenrouxuezhang_tob", name: "温柔学长 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_wenrunxuezhe_tob", name: "温润学者 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_wenshunshaonian_tob", name: "温顺少年 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_guayanxiaoge_tob", name: "寡言小哥 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_xiaohouye_tob", name: "小侯爷 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_naiqixiaosheng_tob", name: "奶气小生 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_xiaosasuixing_tob", name: "潇洒随性 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_wenrouneilian_tob", name: "温柔内敛 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_xuebanantongzhuo_tob", name: "学霸男同桌 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_xuebatongzhuo_tob", name: "学霸同桌 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_yangguangyangyang_tob", name: "阳光洋洋 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_male_wennuanshaonian_tob", name: "温暖少年 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "有声阅读"),
        VoiceOption(id: "ICL_uranus_zh_male_yiqishaonian_tob", name: "意气少年 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_younidashu_tob", name: "油腻大叔 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_youmodaye_tob", name: "幽默大爷 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_youmoshushu_tob", name: "幽默叔叔 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_youroubangzhu_tob", name: "优柔帮主 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_yourougongzi_tob", name: "优柔公子 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_yuanqishaonian_tob", name: "元气少年 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_zhangjianjunzi_tob", name: "仗剑君子 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_zhangjianxiake_tob", name: "仗剑侠客 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_zhengzhiqingnian_tob", name: "正直青年 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_zhishuaiqingnian_tob", name: "直率青年 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_zhongerqingnian_tob", name: "中二青年 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_zifuqingnian_tob", name: "自负青年 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_zixinqingnian_tob", name: "自信青年 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_tiancaitongzhuo_tob", name: "天才同桌 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_male_qingxinmumu_tob", name: "清新沐沐 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_female_wenwanshanshan_tob", name: "温婉珊珊 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_female_reqingaina_tob", name: "热情艾娜 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "客服"),
        VoiceOption(id: "ICL_uranus_zh_male_shuanglangshaonian_tob", name: "爽朗少年 2.0", gender: "男", category: "中文角色与情感 · 男声", tag: "角色扮演"),
        VoiceOption(id: "ICL_uranus_zh_female_qingyingduoduo_tob", name: "轻盈朵朵 2.0", gender: "女", category: "中文角色与情感 · 女声", tag: "客服"),
        VoiceOption(id: "id_female_cesna_uranus_bigtts", name: "Cesna", gender: "女", category: "亚洲多语种 · 女声", tag: "印尼语"),
        VoiceOption(id: "id_male_ikbal_uranus_bigtts", name: "Ikbal", gender: "男", category: "亚洲多语种 · 男声", tag: "印尼语"),
        VoiceOption(id: "vi_female_f01507b_uranus_bigtts", name: "Hannah", gender: "女", category: "亚洲多语种 · 女声", tag: "越南语"),
        VoiceOption(id: "es_male_mariano_uranus_bigtts", name: "Mariano", gender: "男", category: "欧美多语种 · 男声", tag: "西班牙语"),
        VoiceOption(id: "es_female_romina_uranus_bigtts", name: "Romina", gender: "女", category: "欧美多语种 · 女声", tag: "西班牙语"),
        VoiceOption(id: "ms_male_hazeem_uranus_bigtts", name: "Hazeem", gender: "男", category: "欧美多语种 · 男声", tag: "马来语"),
        VoiceOption(id: "ms_female_qis_uranus_bigtts", name: "Qis", gender: "女", category: "欧美多语种 · 女声", tag: "马来语"),
        VoiceOption(id: "th_male_angpao_uranus_bigtts", name: "Angpao", gender: "男", category: "亚洲多语种 · 男声", tag: "泰语"),
        VoiceOption(id: "th_female_elle_uranus_bigtts", name: "Elle", gender: "女", category: "亚洲多语种 · 女声", tag: "泰语"),
        VoiceOption(id: "th_female_cake_uranus_bigtts", name: "Cake", gender: "女", category: "亚洲多语种 · 女声", tag: "泰语"),
        VoiceOption(id: "th_male_paran_uranus_bigtts", name: "Paran", gender: "男", category: "亚洲多语种 · 男声", tag: "泰语"),
        VoiceOption(id: "id_female_prisma_uranus_bigtts", name: "Prisma", gender: "女", category: "亚洲多语种 · 女声", tag: "印尼语"),
        VoiceOption(id: "en_male_ryan_uranus_bigtts", name: "Ryan", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "ja_male_yusuke_uranus_bigtts", name: "Yusuke", gender: "男", category: "亚洲多语种 · 男声", tag: "日语"),
        VoiceOption(id: "tl_male_jonathan-palad_uranus_bigtts", name: "Jonathan-Palad", gender: "男", category: "亚洲多语种 · 男声", tag: "菲律宾语"),
        VoiceOption(id: "mx_male_migu_uranus_bigtts", name: "Migu", gender: "男", category: "欧美多语种 · 男声", tag: "墨西哥西语"),
        VoiceOption(id: "it_male_luca_uranus_bigtts", name: "Luca", gender: "男", category: "欧美多语种 · 男声", tag: "意大利语"),
        VoiceOption(id: "it_male_enzo2_uranus_bigtts", name: "Enzo2", gender: "男", category: "欧美多语种 · 男声", tag: "意大利语"),
        VoiceOption(id: "pt_male_eduardo-s_uranus_bigtts", name: "Eduardo-S", gender: "男", category: "欧美多语种 · 男声", tag: "巴西葡萄牙语"),
        VoiceOption(id: "es_male_angel_uranus_bigtts", name: "Angel", gender: "男", category: "欧美多语种 · 男声", tag: "西班牙语"),
        VoiceOption(id: "es_male_francisc_uranus_bigtts", name: "Francisc", gender: "男", category: "欧美多语种 · 男声", tag: "西班牙语"),
        VoiceOption(id: "ar_female_dina_uranus_bigtts", name: "Dina", gender: "女", category: "亚洲多语种 · 女声", tag: "阿拉伯语（埃及口音）"),
        VoiceOption(id: "ar_female_fatma_uranus_bigtts", name: "Fatma", gender: "女", category: "亚洲多语种 · 女声", tag: "阿拉伯语"),
        VoiceOption(id: "ar_male_youssef_uranus_bigtts", name: "Youssef", gender: "男", category: "亚洲多语种 · 男声", tag: "阿拉伯语"),
        VoiceOption(id: "de_female_bv081_uranus_bigtts", name: "Stella", gender: "女", category: "欧美多语种 · 女声", tag: "德语"),
        VoiceOption(id: "de_male_sven_uranus_bigtts", name: "Sven", gender: "男", category: "欧美多语种 · 男声", tag: "德语"),
        VoiceOption(id: "en_male_adam-imitation_uranus_bigtts", name: "Rowan", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_male_alberto_uranus_bigtts", name: "Alberto", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_male_alex_uranus_bigtts", name: "Alex", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_female_allison_uranus_bigtts", name: "Allison", gender: "女", category: "欧美多语种 · 女声", tag: "美式英语"),
        VoiceOption(id: "en_female_authoritative-british_uranus_bigtts", name: "Charlotte", gender: "女", category: "欧美多语种 · 女声", tag: "英式英语"),
        VoiceOption(id: "en_female_authoritative-informative_uranus_bigtts", name: "Margaret", gender: "女", category: "欧美多语种 · 女声", tag: "美式英语"),
        VoiceOption(id: "en_male_bill-jones_uranus_bigtts", name: "Jones", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_male_bill_jones_corey_uranus_bigtts", name: "Bill", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_male_brad_pitt_p1_uranus_bigtts", name: "Brad_Pitt", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_female_brittney_uranus_bigtts", name: "Brittney", gender: "女", category: "欧美多语种 · 女声", tag: "美式英语"),
        VoiceOption(id: "en_female_brittney_pimintel_uranus_bigtts", name: "Zoe", gender: "女", category: "欧美多语种 · 女声", tag: "美式英语"),
        VoiceOption(id: "en_male_bruce_uranus_bigtts", name: "Adrian", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_male_chandler_p1_uranus_bigtts", name: "Leo", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_male_cowboy-bob_uranus_bigtts", name: "Bob", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_male_cowboy_john_b_uranus_bigtts", name: "John", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_male_david_uranus_bigtts", name: "David", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_male_deep-voice_uranus_bigtts", name: "Orion", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_male_diyuwenrounan_uranus_bigtts", name: "Julian", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_male_evil-guy-oxley_uranus_bigtts", name: "Harrison", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_male_excited-male-voice_uranus_bigtts", name: "Jasper", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_male_father-christmas_uranus_bigtts", name: "Alfred", gender: "男", category: "欧美多语种 · 男声", tag: "英式英语"),
        VoiceOption(id: "en_female_female_tutor_ms-jenny_uranus_bigtts", name: "Holly", gender: "女", category: "欧美多语种 · 女声", tag: "美式英语"),
        VoiceOption(id: "en_male_fernando-martinez_uranus_bigtts", name: "Felix", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_male_godfather_uranus_bigtts", name: "Godfather", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_male_gollum_uranus_bigtts", name: "Gollum", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_male_hades_uranus_bigtts", name: "Beau", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_female_hayley_uranus_bigtts", name: "Hayley", gender: "女", category: "欧美多语种 · 女声", tag: "美式英语"),
        VoiceOption(id: "en_male_jamie_uranus_bigtts", name: "Jamie", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_female_jane_uranus_bigtts", name: "Jane", gender: "女", category: "欧美多语种 · 女声", tag: "美式英语"),
        VoiceOption(id: "en_female_jenny_uranus_bigtts", name: "Jenny", gender: "女", category: "欧美多语种 · 女声", tag: "美式英语"),
        VoiceOption(id: "en_male_jidongchuanjiaoshi_uranus_bigtts", name: "Blaze", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_male_jimmy_uranus_bigtts", name: "Jimmy", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_female_joanne_uranus_bigtts", name: "Joanne", gender: "女", category: "欧美多语种 · 女声", tag: "美式英语"),
        VoiceOption(id: "en_male_joker_uranus_bigtts", name: "Joker", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_male_josh_uranus_bigtts", name: "Josh", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_male_josh_coery_uranus_bigtts", name: "Josiah", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_male_kevin_uranus_bigtts", name: "Kevin", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_male_knightley_uranus_bigtts", name: "Knightley", gender: "男", category: "欧美多语种 · 男声", tag: "英式英语"),
        VoiceOption(id: "en_female_lana_del_rey_kelley_d_p1_uranus_bigtts", name: "Lynn", gender: "女", category: "欧美多语种 · 女声", tag: "美式英语"),
        VoiceOption(id: "en_female_lana_del_rey_parky_s_p1_uranus_bigtts", name: "Ivy", gender: "女", category: "欧美多语种 · 女声", tag: "美式英语"),
        VoiceOption(id: "en_male_marcus_uranus_bigtts", name: "Marcus", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_female_mel_uranus_bigtts", name: "Mel", gender: "女", category: "欧美多语种 · 女声", tag: "美式英语"),
        VoiceOption(id: "en_male_michael_uranus_bigtts", name: "Hank", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_male_michael-mouse_uranus_bigtts", name: "Chip", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_male_michael_kevin_uranus_bigtts", name: "Michael_Kevin", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_male_motivational-coach_uranus_bigtts", name: "Rory", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_female_myra_uranus_bigtts", name: "Myra", gender: "女", category: "欧美多语种 · 女声", tag: "美式英语"),
        VoiceOption(id: "en_female_myra_cmb_uranus_bigtts", name: "Sunny", gender: "女", category: "欧美多语种 · 女声", tag: "美式英语"),
        VoiceOption(id: "en_female_nadia_uranus_bigtts", name: "Blair", gender: "女", category: "欧美多语种 · 女声", tag: "美式英语"),
        VoiceOption(id: "en_female_natasha_uranus_bigtts", name: "Natasha", gender: "女", category: "欧美多语种 · 女声", tag: "美式英语"),
        VoiceOption(id: "en_female_pleasant-female_uranus_bigtts", name: "Elaine", gender: "女", category: "欧美多语种 · 女声", tag: "美式英语"),
        VoiceOption(id: "en_female_rachel_p1_uranus_bigtts", name: "Rachel", gender: "女", category: "欧美多语种 · 女声", tag: "美式英语"),
        VoiceOption(id: "en_male_ronald_uranus_bigtts", name: "Ronald", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_male_russell_uranus_bigtts", name: "Russell", gender: "男", category: "欧美多语种 · 男声", tag: "英式英语"),
        VoiceOption(id: "en_female_scarlet_p1_uranus_bigtts", name: "Scarlet", gender: "女", category: "欧美多语种 · 女声", tag: "美式英语"),
        VoiceOption(id: "en_female_sharron_uranus_bigtts", name: "Sharron", gender: "女", category: "欧美多语种 · 女声", tag: "美式英语"),
        VoiceOption(id: "en_male_simba_p1_uranus_bigtts", name: "Simba", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_female_skye_uranus_bigtts", name: "Skye", gender: "女", category: "欧美多语种 · 女声", tag: "美式英语"),
        VoiceOption(id: "en_male_tom_hiddleston_p1_uranus_bigtts", name: "Tom", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_male_valentino_uranus_bigtts", name: "Valentino", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_male_valentino_corey_uranus_bigtts", name: "Clark", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_female_wenrouzhishijieshuonv_uranus_bigtts", name: "Megan", gender: "女", category: "欧美多语种 · 女声", tag: "美式英语"),
        VoiceOption(id: "en_female_xinwenjieshuonv_uranus_bigtts", name: "Kayla", gender: "女", category: "欧美多语种 · 女声", tag: "美式英语"),
        VoiceOption(id: "en_male_yangguangjieshuonan_uranus_bigtts", name: "Dylan", gender: "男", category: "欧美多语种 · 男声", tag: "美式英语"),
        VoiceOption(id: "en_female_zendaya_p1_uranus_bigtts", name: "Zendaya", gender: "女", category: "欧美多语种 · 女声", tag: "美式英语"),
        VoiceOption(id: "es_female_bv084_uranus_bigtts", name: "Gracie", gender: "女", category: "欧美多语种 · 女声", tag: "西班牙语"),
        VoiceOption(id: "es_male_dani_uranus_bigtts", name: "Dani", gender: "男", category: "欧美多语种 · 男声", tag: "西班牙语"),
        VoiceOption(id: "es_male_guillem_uranus_bigtts", name: "Guillem", gender: "男", category: "欧美多语种 · 男声", tag: "西班牙语"),
        VoiceOption(id: "es_female_ht_mx_f6_uranus_bigtts", name: "Marisol", gender: "女", category: "欧美多语种 · 女声", tag: "西班牙语"),
        VoiceOption(id: "fr_female_fr_bv078_uranus_bigtts", name: "Simone", gender: "女", category: "欧美多语种 · 女声", tag: "法语"),
        VoiceOption(id: "fr_female_fr_f47_uranus_bigtts", name: "Camille", gender: "女", category: "欧美多语种 · 女声", tag: "法语"),
        VoiceOption(id: "fr_male_fr_m29_uranus_bigtts", name: "Maurice", gender: "男", category: "欧美多语种 · 男声", tag: "法语"),
        VoiceOption(id: "fr_male_usseau_uranus_bigtts", name: "Usseau", gender: "男", category: "欧美多语种 · 男声", tag: "法语"),
        VoiceOption(id: "id_male_bv160_uranus_bigtts", name: "Rocco", gender: "男", category: "亚洲多语种 · 男声", tag: "印尼语"),
        VoiceOption(id: "id_male_bv160dialogue_uranus_bigtts", name: "Jude", gender: "男", category: "亚洲多语种 · 男声", tag: "印尼语"),
        VoiceOption(id: "id_male_bv160narration_uranus_bigtts", name: "Hugo", gender: "男", category: "亚洲多语种 · 男声", tag: "印尼语"),
        VoiceOption(id: "id_female_bv161_uranus_bigtts", name: "Clara", gender: "女", category: "亚洲多语种 · 女声", tag: "印尼语"),
        VoiceOption(id: "id_female_bv161dialogue_uranus_bigtts", name: "Sylvia", gender: "女", category: "亚洲多语种 · 女声", tag: "印尼语"),
        VoiceOption(id: "id_female_bv161narration_uranus_bigtts", name: "Celeste", gender: "女", category: "亚洲多语种 · 女声", tag: "印尼语"),
        VoiceOption(id: "id_female_bv164_uranus_bigtts", name: "Crew", gender: "女", category: "亚洲多语种 · 女声", tag: "印尼语"),
        VoiceOption(id: "id_male_bv164dialogue_uranus_bigtts", name: "Elian", gender: "男", category: "亚洲多语种 · 男声", tag: "印尼语"),
        VoiceOption(id: "id_male_bv164narration_uranus_bigtts", name: "Ronan", gender: "男", category: "亚洲多语种 · 男声", tag: "印尼语"),
        VoiceOption(id: "id_female_f20_uranus_bigtts", name: "Chloe", gender: "女", category: "亚洲多语种 · 女声", tag: "印尼语"),
        VoiceOption(id: "id_male_han_uranus_bigtts", name: "Han", gender: "男", category: "亚洲多语种 · 男声", tag: "印尼语"),
        VoiceOption(id: "id_male_m08_uranus_bigtts", name: "Kyle", gender: "男", category: "亚洲多语种 · 男声", tag: "印尼语"),
        VoiceOption(id: "id_female_phulia_uranus_bigtts", name: "Phulia", gender: "女", category: "亚洲多语种 · 女声", tag: "印尼语"),
        VoiceOption(id: "ja_female_bv024_uranus_bigtts", name: "Bonnie", gender: "女", category: "亚洲多语种 · 女声", tag: "日语"),
        VoiceOption(id: "ja_female_bv520_uranus_bigtts", name: "Poppy", gender: "女", category: "亚洲多语种 · 女声", tag: "日语"),
        VoiceOption(id: "ja_female_bv521_uranus_bigtts", name: "Aoi", gender: "女", category: "亚洲多语种 · 女声", tag: "日语"),
        VoiceOption(id: "ja_female_bv522_uranus_bigtts", name: "Hana", gender: "女", category: "亚洲多语种 · 女声", tag: "日语"),
        VoiceOption(id: "ja_female_bv523_uranus_bigtts", name: "Lily", gender: "女", category: "亚洲多语种 · 女声", tag: "日语"),
        VoiceOption(id: "ja_male_bv524_uranus_bigtts", name: "Ken", gender: "男", category: "亚洲多语种 · 男声", tag: "日语"),
        VoiceOption(id: "ja_female_minimi_uranus_bigtts", name: "Minimi", gender: "女", category: "亚洲多语种 · 女声", tag: "日语"),
        VoiceOption(id: "ja_female_shirou_uranus_bigtts", name: "Shirou", gender: "女", category: "亚洲多语种 · 女声", tag: "日语"),
        VoiceOption(id: "ko_male_bv545_uranus_bigtts", name: "Jay", gender: "男", category: "亚洲多语种 · 男声", tag: "韩语"),
        VoiceOption(id: "ko_female_bv546_uranus_bigtts", name: "Momo", gender: "女", category: "亚洲多语种 · 女声", tag: "韩语"),
        VoiceOption(id: "ko_male_m03_uranus_bigtts", name: "Minho", gender: "男", category: "亚洲多语种 · 男声", tag: "韩语"),
        VoiceOption(id: "ko_male_shane_uranus_bigtts", name: "Shane", gender: "男", category: "亚洲多语种 · 男声", tag: "韩语"),
        VoiceOption(id: "ms_male_ham_uranus_bigtts", name: "Ham", gender: "男", category: "欧美多语种 · 男声", tag: "马来语"),
        VoiceOption(id: "ms_male_naim_uranus_bigtts", name: "Naim", gender: "男", category: "欧美多语种 · 男声", tag: "马来语"),
        VoiceOption(id: "mx_female_bv065_uranus_bigtts", name: "Irene", gender: "女", category: "欧美多语种 · 女声", tag: "墨西哥西语"),
        VoiceOption(id: "mx_male_bv165dialogue_uranus_bigtts", name: "Diego", gender: "男", category: "欧美多语种 · 男声", tag: "墨西哥西语"),
        VoiceOption(id: "mx_male_bv165narrator_uranus_bigtts", name: "Marcos", gender: "男", category: "欧美多语种 · 男声", tag: "墨西哥西语"),
        VoiceOption(id: "mx_female_bv166dialogue_uranus_bigtts", name: "Lucy", gender: "女", category: "欧美多语种 · 女声", tag: "墨西哥西语"),
        VoiceOption(id: "mx_female_bv166emotion_uranus_bigtts", name: "Rosa", gender: "女", category: "欧美多语种 · 女声", tag: "墨西哥西语"),
        VoiceOption(id: "mx_female_bv166narrator_uranus_bigtts", name: "Freya", gender: "女", category: "欧美多语种 · 女声", tag: "墨西哥西语"),
        VoiceOption(id: "mx_male_felipe_uranus_bigtts", name: "Felipe", gender: "男", category: "欧美多语种 · 男声", tag: "墨西哥西语"),
        VoiceOption(id: "mx_male_ht_mx_m012_uranus_bigtts", name: "Derek", gender: "男", category: "欧美多语种 · 男声", tag: "墨西哥西语"),
        VoiceOption(id: "mx_female_leslie_uranus_bigtts", name: "Leslie", gender: "女", category: "欧美多语种 · 女声", tag: "墨西哥西语"),
        VoiceOption(id: "mx_male_marcelo_uranus_bigtts", name: "Marcelo", gender: "男", category: "欧美多语种 · 男声", tag: "墨西哥西语"),
        VoiceOption(id: "pt_male_bv172_uranus_bigtts", name: "Sam", gender: "男", category: "欧美多语种 · 男声", tag: "巴西葡萄牙语"),
        VoiceOption(id: "pt_male_bv172dialogue_uranus_bigtts", name: "Walter", gender: "男", category: "欧美多语种 · 男声", tag: "巴西葡萄牙语"),
        VoiceOption(id: "pt_male_bv172emotion_uranus_bigtts", name: "Vincent", gender: "男", category: "欧美多语种 · 男声", tag: "巴西葡萄牙语"),
        VoiceOption(id: "pt_male_bv172narrator_uranus_bigtts", name: "Miles", gender: "男", category: "欧美多语种 · 男声", tag: "巴西葡萄牙语"),
        VoiceOption(id: "pt_female_bv173_uranus_bigtts", name: "Diana", gender: "女", category: "欧美多语种 · 女声", tag: "巴西葡萄牙语"),
        VoiceOption(id: "pt_female_bv173dialogue_uranus_bigtts", name: "Elena", gender: "女", category: "欧美多语种 · 女声", tag: "巴西葡萄牙语"),
        VoiceOption(id: "pt_female_bv173emotion_uranus_bigtts", name: "Lola", gender: "女", category: "欧美多语种 · 女声", tag: "巴西葡萄牙语"),
        VoiceOption(id: "pt_female_bv173narrator_uranus_bigtts", name: "Emma", gender: "女", category: "欧美多语种 · 女声", tag: "巴西葡萄牙语"),
        VoiceOption(id: "pt_female_bv530_uranus_bigtts", name: "Sofia", gender: "女", category: "欧美多语种 · 女声", tag: "巴西葡萄牙语"),
        VoiceOption(id: "pt_male_bv531_uranus_bigtts", name: "Arthur", gender: "男", category: "欧美多语种 · 男声", tag: "巴西葡萄牙语"),
        VoiceOption(id: "pt_female_mari_uranus_bigtts", name: "Mari", gender: "女", category: "欧美多语种 · 女声", tag: "巴西葡萄牙语"),
        VoiceOption(id: "pt_male_martins_uranus_bigtts", name: "Toby", gender: "男", category: "欧美多语种 · 男声", tag: "巴西葡萄牙语"),
        VoiceOption(id: "pt_male_rael_uranus_bigtts", name: "Rael", gender: "男", category: "欧美多语种 · 男声", tag: "巴西葡萄牙语"),
        VoiceOption(id: "ru_female_af07_uranus_bigtts", name: "Amelia", gender: "女", category: "欧美多语种 · 女声", tag: "俄语"),
        VoiceOption(id: "ru_female_irinae_uranus_bigtts", name: "Irinae", gender: "女", category: "欧美多语种 · 女声", tag: "俄语"),
        VoiceOption(id: "ru_male_pavel_uranus_bigtts", name: "Pavel", gender: "男", category: "欧美多语种 · 男声", tag: "俄语"),
        VoiceOption(id: "ru_female_sophie_uranus_bigtts", name: "Ksenia", gender: "女", category: "欧美多语种 · 女声", tag: "俄语"),
        VoiceOption(id: "ru_male_vlad_uranus_bigtts", name: "Silas", gender: "男", category: "欧美多语种 · 男声", tag: "俄语"),
        VoiceOption(id: "th_female_bv568_angry_uranus_bigtts", name: "Valeria", gender: "女", category: "亚洲多语种 · 女声", tag: "泰语"),
        VoiceOption(id: "th_female_bv568_fear_uranus_bigtts", name: "Iris", gender: "女", category: "亚洲多语种 · 女声", tag: "泰语"),
        VoiceOption(id: "th_female_bv568_happy_uranus_bigtts", name: "Zara", gender: "女", category: "亚洲多语种 · 女声", tag: "泰语"),
        VoiceOption(id: "th_female_bv568_hate_uranus_bigtts", name: "Valentina", gender: "女", category: "亚洲多语种 · 女声", tag: "泰语"),
        VoiceOption(id: "th_female_bv568_neutral_uranus_bigtts", name: "Mildred", gender: "女", category: "亚洲多语种 · 女声", tag: "泰语"),
        VoiceOption(id: "th_female_bv568_sad_uranus_bigtts", name: "Lydia", gender: "女", category: "亚洲多语种 · 女声", tag: "泰语"),
        VoiceOption(id: "th_female_bv568_suprise_uranus_bigtts", name: "Phoebe", gender: "女", category: "亚洲多语种 · 女声", tag: "泰语"),
        VoiceOption(id: "tl_female_annika_uranus_bigtts", name: "Annika", gender: "女", category: "亚洲多语种 · 女声", tag: "菲律宾语"),
        VoiceOption(id: "tl_male_ed_uranus_bigtts", name: "Ed", gender: "男", category: "亚洲多语种 · 男声", tag: "菲律宾语"),
        VoiceOption(id: "tl_female_hervie_uranus_bigtts", name: "Hervie", gender: "女", category: "亚洲多语种 · 女声", tag: "菲律宾语"),
        VoiceOption(id: "vi_female_hong_uranus_bigtts", name: "Hong", gender: "女", category: "亚洲多语种 · 女声", tag: "越南语"),
        VoiceOption(id: "vi_female_ling_uranus_bigtts", name: "Ling", gender: "女", category: "亚洲多语种 · 女声", tag: "越南语"),
        VoiceOption(id: "vi_female_linh_uranus_bigtts", name: "Linh", gender: "女", category: "亚洲多语种 · 女声", tag: "越南语"),
        VoiceOption(id: "vi_female_partner_uranus_bigtts", name: "Partner", gender: "女", category: "亚洲多语种 · 女声", tag: "越南语"),
        VoiceOption(id: "vi_female_ruan_uranus_bigtts", name: "Ruan", gender: "女", category: "亚洲多语种 · 女声", tag: "越南语"),
        VoiceOption(id: "vi_female_wu_uranus_bigtts", name: "Wu", gender: "女", category: "亚洲多语种 · 女声", tag: "越南语"),
        VoiceOption(id: "vi_male_wumg_uranus_bigtts", name: "Wumg", gender: "男", category: "亚洲多语种 · 男声", tag: "越南语"),
        VoiceOption(id: "it_male_enzo_uranus_bigtts", name: "Enzo", gender: "男", category: "欧美多语种 · 男声", tag: "意大利语"),
    ]

    static let volcV2FeaturedIds: [String] = [
        "zh_female_tianmeitaozi_uranus_bigtts",
        "ICL_uranus_zh_female_wenrounvshen_tob",
        "zh_female_wenroushunv_uranus_bigtts",
        "zh_female_wenrouxiaoya_uranus_bigtts",
        "zh_female_vv_uranus_bigtts",
        "zh_female_xiaohe_uranus_bigtts",
        "zh_female_tuanzi_uranus_bigtts",
        "zh_male_m191_uranus_bigtts",
        "zh_male_taocheng_uranus_bigtts",
        "zh_male_wenrouxiaoge_uranus_bigtts",
        "zh_male_liufei_uranus_bigtts",
        "ICL_uranus_zh_male_ruyajunzi_tob",
    ]

    static let grokVoices: [VoiceOption] = [
        VoiceOption(id: "eve", name: "Eve", gender: "女", category: "Grok 女声", tag: "活力明亮"),
        VoiceOption(id: "ara", name: "Ara", gender: "女", category: "Grok 女声", tag: "温暖对话"),
        VoiceOption(id: "rex", name: "Rex", gender: "男", category: "Grok 男声", tag: "清晰专业"),
        VoiceOption(id: "sal", name: "Sal", gender: "中", category: "Grok 均衡声", tag: "顺滑均衡"),
        VoiceOption(id: "leo", name: "Leo", gender: "男", category: "Grok 男声", tag: "浑厚有力"),
    ]

    static let geminiVoices: [VoiceOption] = [
        VoiceOption(id: "Kore", name: "Kore", gender: "女", category: "Gemini 女声", tag: "清亮坚定"),
        VoiceOption(id: "Aoede", name: "Aoede", gender: "女", category: "Gemini 女声", tag: "温婉轻盈"),
        VoiceOption(id: "Leda", name: "Leda", gender: "女", category: "Gemini 女声", tag: "青春柔和"),
        VoiceOption(id: "Zephyr", name: "Zephyr", gender: "女", category: "Gemini 女声", tag: "明亮轻快"),
        VoiceOption(id: "Callirrhoe", name: "Callirrhoe", gender: "女", category: "Gemini 女声", tag: "随和舒展"),
        VoiceOption(id: "Autonoe", name: "Autonoe", gender: "女", category: "Gemini 女声", tag: "明快清澈"),
        VoiceOption(id: "Despina", name: "Despina", gender: "女", category: "Gemini 女声", tag: "丝滑柔顺"),
        VoiceOption(id: "Erinome", name: "Erinome", gender: "女", category: "Gemini 女声", tag: "清晰干练"),
        VoiceOption(id: "Laomedeia", name: "Laomedeia", gender: "女", category: "Gemini 女声", tag: "活泼昂扬"),
        VoiceOption(id: "Pulcherrima", name: "Pulcherrima", gender: "女", category: "Gemini 女声", tag: "清脆直接"),
        VoiceOption(id: "Sulafat", name: "Sulafat", gender: "女", category: "Gemini 女声", tag: "温暖亲和"),
        VoiceOption(id: "Vindemiatrix", name: "Vindemiatrix", gender: "女", category: "Gemini 女声", tag: "温柔恬静"),
        VoiceOption(id: "Achernar", name: "Achernar", gender: "女", category: "Gemini 女声", tag: "轻柔温润"),
        VoiceOption(id: "Gacrux", name: "Gacrux", gender: "女", category: "Gemini 女声", tag: "成熟知性"),
        VoiceOption(id: "Puck", name: "Puck", gender: "男", category: "Gemini 男声", tag: "阳光活力"),
        VoiceOption(id: "Charon", name: "Charon", gender: "男", category: "Gemini 男声", tag: "沉稳播音"),
        VoiceOption(id: "Fenrir", name: "Fenrir", gender: "男", category: "Gemini 男声", tag: "浑厚激情"),
        VoiceOption(id: "Orus", name: "Orus", gender: "男", category: "Gemini 男声", tag: "坚定干脆"),
        VoiceOption(id: "Enceladus", name: "Enceladus", gender: "男", category: "Gemini 男声", tag: "磁性呼吸感"),
        VoiceOption(id: "Iapetus", name: "Iapetus", gender: "男", category: "Gemini 男声", tag: "清朗干净"),
        VoiceOption(id: "Umbriel", name: "Umbriel", gender: "男", category: "Gemini 男声", tag: "松弛随性"),
        VoiceOption(id: "Algieba", name: "Algieba", gender: "男", category: "Gemini 男声", tag: "顺滑醇厚"),
        VoiceOption(id: "Algenib", name: "Algenib", gender: "男", category: "Gemini 男声", tag: "低沉沙哑"),
        VoiceOption(id: "Rasalgethi", name: "Rasalgethi", gender: "男", category: "Gemini 男声", tag: "知性解说"),
        VoiceOption(id: "Alnilam", name: "Alnilam", gender: "男", category: "Gemini 男声", tag: "稳重有力"),
        VoiceOption(id: "Schedar", name: "Schedar", gender: "男", category: "Gemini 男声", tag: "平和自然"),
        VoiceOption(id: "Achird", name: "Achird", gender: "男", category: "Gemini 男声", tag: "友善亲切"),
        VoiceOption(id: "Zubenelgenubi", name: "Zubenelgenubi", gender: "男", category: "Gemini 男声", tag: "随和日常"),
        VoiceOption(id: "Sadachbia", name: "Sadachbia", gender: "男", category: "Gemini 男声", tag: "生动活泼"),
        VoiceOption(id: "Sadaltager", name: "Sadaltager", gender: "男", category: "Gemini 男声", tag: "博学沉着"),
    ]

    static let openAIVoices: [VoiceOption] = [
        VoiceOption(id: "coral", name: "Coral", gender: "女", category: "OpenAI 女声", tag: "温暖亲和"),
        VoiceOption(id: "nova", name: "Nova", gender: "女", category: "OpenAI 女声", tag: "明亮活力"),
        VoiceOption(id: "shimmer", name: "Shimmer", gender: "女", category: "OpenAI 女声", tag: "清澈柔和"),
        VoiceOption(id: "sage", name: "Sage", gender: "女", category: "OpenAI 女声", tag: "沉静知性"),
        VoiceOption(id: "marin", name: "Marin", gender: "女", category: "OpenAI 女声", tag: "自然清晰"),
        VoiceOption(id: "alloy", name: "Alloy", gender: "中", category: "OpenAI 男声与中性", tag: "平衡自然"),
        VoiceOption(id: "ash", name: "Ash", gender: "男", category: "OpenAI 男声与中性", tag: "沉稳清晰"),
        VoiceOption(id: "ballad", name: "Ballad", gender: "男", category: "OpenAI 男声与中性", tag: "温暖抒情"),
        VoiceOption(id: "cedar", name: "Cedar", gender: "男", category: "OpenAI 男声与中性", tag: "温润厚实"),
        VoiceOption(id: "echo", name: "Echo", gender: "男", category: "OpenAI 男声与中性", tag: "柔和顺滑"),
        VoiceOption(id: "fable", name: "Fable", gender: "男", category: "OpenAI 男声与中性", tag: "英式叙事"),
        VoiceOption(id: "onyx", name: "Onyx", gender: "男", category: "OpenAI 男声与中性", tag: "深沉浑厚"),
        VoiceOption(id: "verse", name: "Verse", gender: "男", category: "OpenAI 男声与中性", tag: "富有表现力"),
    ]

    static let siliconFlowVoices: [VoiceOption] = [
        VoiceOption(id: "FunAudioLLM/CosyVoice2-0.5B:anna", name: "Anna", gender: "女", category: "硅基流动 · 女声", tag: "沉稳女声"),
        VoiceOption(id: "FunAudioLLM/CosyVoice2-0.5B:bella", name: "Bella", gender: "女", category: "硅基流动 · 女声", tag: "激情女声"),
        VoiceOption(id: "FunAudioLLM/CosyVoice2-0.5B:claire", name: "Claire", gender: "女", category: "硅基流动 · 女声", tag: "温柔女声"),
        VoiceOption(id: "FunAudioLLM/CosyVoice2-0.5B:diana", name: "Diana", gender: "女", category: "硅基流动 · 女声", tag: "欢快女声"),
        VoiceOption(id: "FunAudioLLM/CosyVoice2-0.5B:alex", name: "Alex", gender: "男", category: "硅基流动 · 男声", tag: "沉稳男声"),
        VoiceOption(id: "FunAudioLLM/CosyVoice2-0.5B:benjamin", name: "Benjamin", gender: "男", category: "硅基流动 · 男声", tag: "低沉男声"),
        VoiceOption(id: "FunAudioLLM/CosyVoice2-0.5B:charles", name: "Charles", gender: "男", category: "硅基流动 · 男声", tag: "磁性男声"),
        VoiceOption(id: "FunAudioLLM/CosyVoice2-0.5B:david", name: "David", gender: "男", category: "硅基流动 · 男声", tag: "欢快男声"),
    ]

    static let localOpenSourceVoices: [VoiceOption] = [
        VoiceOption(id: "zf_xiaobei", name: "小北", gender: "女", category: "Kokoro · 中文女声", tag: "自然女声"),
        VoiceOption(id: "zf_xiaoni", name: "小妮", gender: "女", category: "Kokoro · 中文女声", tag: "清甜女声"),
        VoiceOption(id: "zf_xiaoxiao", name: "晓晓", gender: "女", category: "Kokoro · 中文女声", tag: "温柔女声"),
        VoiceOption(id: "zf_xiaoyi", name: "晓伊", gender: "女", category: "Kokoro · 中文女声", tag: "轻快女声"),
        VoiceOption(id: "zm_yunjian", name: "云健", gender: "男", category: "Kokoro · 中文男声", tag: "沉稳男声"),
        VoiceOption(id: "zm_yunxi", name: "云希", gender: "男", category: "Kokoro · 中文男声", tag: "清朗少年"),
        VoiceOption(id: "zm_yunxia", name: "云夏", gender: "男", category: "Kokoro · 中文男声", tag: "活力男声"),
        VoiceOption(id: "zm_yunyang", name: "云扬", gender: "男", category: "Kokoro · 中文男声", tag: "新闻播音"),
        VoiceOption(id: "af_heart", name: "Heart", gender: "女", category: "Kokoro · 英语音色", tag: "美音女声"),
        VoiceOption(id: "af_bella", name: "Bella", gender: "女", category: "Kokoro · 英语音色", tag: "美音女声"),
        VoiceOption(id: "am_michael", name: "Michael", gender: "男", category: "Kokoro · 英语音色", tag: "美音男声"),
        VoiceOption(id: "am_adam", name: "Adam", gender: "男", category: "Kokoro · 英语音色", tag: "美音男声"),
        VoiceOption(id: "zh-CN-XiaoxiaoNeural", name: "晓晓 Neural", gender: "女", category: "Edge-TTS 兼容 · 中文", tag: "温柔女声"),
        VoiceOption(id: "zh-CN-XiaoyiNeural", name: "晓伊 Neural", gender: "女", category: "Edge-TTS 兼容 · 中文", tag: "活泼女声"),
        VoiceOption(id: "zh-TW-HsiaoChenNeural", name: "晓臻 Neural", gender: "女", category: "Edge-TTS 兼容 · 中文", tag: "台湾女声"),
        VoiceOption(id: "zh-CN-YunxiNeural", name: "云希 Neural", gender: "男", category: "Edge-TTS 兼容 · 中文", tag: "清朗男声"),
        VoiceOption(id: "zh-CN-YunjianNeural", name: "云健 Neural", gender: "男", category: "Edge-TTS 兼容 · 中文", tag: "解说男声"),
        VoiceOption(id: "zh-CN-YunyangNeural", name: "云扬 Neural", gender: "男", category: "Edge-TTS 兼容 · 中文", tag: "播音男声"),
    ]
}

private var menuActionAssocKey: UInt8 = 0

final class MenuActionBox: NSObject {
    let run: () -> Void
    init(_ run: @escaping () -> Void) { self.run = run }
    @objc func invoke(_ sender: Any?) { run() }
}

extension NSMenuItem {
    static func actionItem(title: String, checked: Bool = false, _ handler: @escaping () -> Void) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(MenuActionBox.invoke(_:)), keyEquivalent: "")
        let box = MenuActionBox(handler)
        item.target = box
        item.state = checked ? .on : .off
        objc_setAssociatedObject(item, &menuActionAssocKey, box, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        return item
    }
}

extension VoiceCatalog {
    static func options(forVolc version: VolcVersion) -> [VoiceOption] {
        version == .v3 ? volcV3 : volcV2
    }

    static func featuredIds(forVolc version: VolcVersion) -> [String] {
        version == .v3 ? volcV3FeaturedIds : volcV2FeaturedIds
    }

    static func findVolcVoice(id: String, version: VolcVersion) -> VoiceOption? {
        let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
        return options(forVolc: version).first { $0.id == trimmed }
    }

    static func findGrokVoice(id: String) -> VoiceOption? {
        let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
        return grokVoices.first { $0.id.caseInsensitiveCompare(trimmed) == .orderedSame }
    }

    static func findGeminiVoice(id: String) -> VoiceOption? {
        let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
        return geminiVoices.first { $0.id.caseInsensitiveCompare(trimmed) == .orderedSame }
    }

    static func openAICompatibleCatalog(for urlString: String) -> (models: [(id: String, label: String)], voices: [VoiceOption]) {
        let lower = urlString.lowercased()
        if lower.contains("api.openai.com") {
            return (
                models: [
                    ("gpt-4o-mini-tts", L("gpt-4o-mini-tts (Natural · Recommended)", "gpt-4o-mini-tts（新一代自然语音 · 推荐）")),
                    ("tts-1", L("tts-1 (Standard low-latency)", "tts-1（标准低延迟）")),
                    ("tts-1-hd", L("tts-1-hd (High definition)", "tts-1-hd（高清音质）")),
                ],
                voices: openAIVoices
            )
        }
        if lower.contains("siliconflow.cn") {
            return (
                models: [
                    ("FunAudioLLM/CosyVoice2-0.5B", L("FunAudioLLM/CosyVoice2-0.5B (Recommended)", "FunAudioLLM/CosyVoice2-0.5B（推荐）")),
                    ("fnlp/MOSS-TTSD-v0.5", "fnlp/MOSS-TTSD-v0.5"),
                ],
                voices: siliconFlowVoices
            )
        }
        if lower.contains("127.0.0.1") || lower.contains("localhost") || lower.contains("::1") || lower.contains("192.168.") || lower.contains("10.") {
            return (
                models: [
                    ("kokoro", L("kokoro (Kokoro-FastAPI local)", "kokoro（Kokoro-FastAPI 本地模型）")),
                    ("tts-1", L("tts-1 (Edge-TTS / OpenedAI-Speech)", "tts-1（Edge-TTS / OpenedAI-Speech 通用）")),
                    ("cosyvoice", L("cosyvoice (Local CosyVoice)", "cosyvoice（本地 CosyVoice）")),
                ],
                voices: localOpenSourceVoices
            )
        }
        // Third-party relay / aggregator: offer OpenAI + SiliconFlow + common voices together + auto-probe
        return (
            models: [
                ("gpt-4o-mini-tts", L("gpt-4o-mini-tts (Common OpenAI relay)", "gpt-4o-mini-tts（OpenAI 中转常用）")),
                ("tts-1", L("tts-1 (Universal compatible)", "tts-1（通用兼容模型名）")),
                ("tts-1-hd", L("tts-1-hd (OpenAI HD)", "tts-1-hd（OpenAI HD）")),
                ("FunAudioLLM/CosyVoice2-0.5B", "FunAudioLLM/CosyVoice2-0.5B"),
            ],
            voices: openAIVoices + siliconFlowVoices + localOpenSourceVoices
        )
    }

    private static func appendGroupedSubmenus(into menu: NSMenu, voices: [VoiceOption], currentId: String, onSelect: @escaping (VoiceOption) -> Void) {
        var order: [String] = []
        var byCat: [String: [VoiceOption]] = [:]
        for v in voices {
            if byCat[v.category] == nil { order.append(v.category); byCat[v.category] = [] }
            byCat[v.category]!.append(v)
        }
        let chunkSize = 36
        for cat in order {
            guard let list = byCat[cat], !list.isEmpty else { continue }
            let catTitle = L10n.category(cat)
            if list.count <= chunkSize {
                let sub = NSMenu(title: catTitle)
                var hasCurrent = false
                for opt in list {
                    let isCur = (opt.id == currentId)
                    if isCur { hasCurrent = true }
                    sub.addItem(.actionItem(title: opt.displayLabel, checked: isCur) { onSelect(opt) })
                }
                let parent = NSMenuItem(title: L("\(catTitle) (\(list.count))", "\(catTitle)（\(list.count)）"), action: nil, keyEquivalent: "")
                parent.state = hasCurrent ? .on : .off
                parent.submenu = sub
                menu.addItem(parent)
            } else {
                var start = 0
                while start < list.count {
                    let end = min(start + chunkSize, list.count)
                    let slice = list[start..<end]
                    let subTitle = "\(catTitle) \(start + 1)–\(end)"
                    let sub = NSMenu(title: subTitle)
                    var hasCurrent = false
                    for opt in slice {
                        let isCur = (opt.id == currentId)
                        if isCur { hasCurrent = true }
                        sub.addItem(.actionItem(title: opt.displayLabel, checked: isCur) { onSelect(opt) })
                    }
                    let parent = NSMenuItem(title: subTitle, action: nil, keyEquivalent: "")
                    parent.state = hasCurrent ? .on : .off
                    parent.submenu = sub
                    menu.addItem(parent)
                    start = end
                }
            }
        }
    }

    static func buildVoiceMenu(featuredIds: [String] = [],
                               allVoices: [VoiceOption],
                               discovered: [VoiceOption] = [],
                               currentId: String,
                               manualItemTitle: String? = nil,
                               isManualActive: Bool = false,
                               onSelect: @escaping (VoiceOption) -> Void,
                               onManual: (() -> Void)? = nil) -> NSMenu {
        let menu = NSMenu()
        let cur = currentId.trimmingCharacters(in: .whitespacesAndNewlines)

        if !discovered.isEmpty {
            let hdr = NSMenuItem(title: Lfmt("Discovered Voices ({0})", "当前平台探测到的音色（{0}）", ["\(discovered.count)"]), action: nil, keyEquivalent: "")
            hdr.isEnabled = false
            menu.addItem(hdr)
            if discovered.count <= 28 {
                for opt in discovered {
                    menu.addItem(.actionItem(title: opt.displayLabel, checked: opt.id == cur) { onSelect(opt) })
                }
            } else {
                appendGroupedSubmenus(into: menu, voices: discovered, currentId: cur, onSelect: onSelect)
            }
            menu.addItem(.separator())
        }

        if !featuredIds.isEmpty {
            let byId = Dictionary(uniqueKeysWithValues: allVoices.map { ($0.id, $0) })
            let featured = featuredIds.compactMap { byId[$0] }
            if !featured.isEmpty {
                let hdr = NSMenuItem(title: L("Recommended Voices", "常用推荐（男女声）"), action: nil, keyEquivalent: "")
                hdr.isEnabled = false
                menu.addItem(hdr)
                for opt in featured {
                    menu.addItem(.actionItem(title: opt.displayLabel, checked: opt.id == cur && !isManualActive) { onSelect(opt) })
                }
                menu.addItem(.separator())
            }
        }

        if !allVoices.isEmpty {
            let hdr = NSMenuItem(title: Lfmt("All Voice Categories ({0} total)", "全部音色分类（共 {0} 款）", ["\(allVoices.count)"]), action: nil, keyEquivalent: "")
            hdr.isEnabled = false
            menu.addItem(hdr)
            appendGroupedSubmenus(into: menu, voices: allVoices, currentId: isManualActive ? "" : cur, onSelect: onSelect)
        }

        if let manualTitle = manualItemTitle, let onManual {
            menu.addItem(.separator())
            menu.addItem(.actionItem(title: manualTitle, checked: isManualActive) { onManual() })
        }
        return menu
    }

    static func buildModelMenu(presets: [(id: String, label: String)],
                               discovered: [String] = [],
                               currentModel: String,
                               sectionTitle: String? = nil,
                               onSelect: @escaping (String) -> Void) -> NSMenu {
        let menu = NSMenu()
        let cur = currentModel.trimmingCharacters(in: .whitespacesAndNewlines)
        if !discovered.isEmpty {
            let hdr = NSMenuItem(title: Lfmt("Discovered Models ({0})", "当前接口探测到的模型（{0}）", ["\(discovered.count)"]), action: nil, keyEquivalent: "")
            hdr.isEnabled = false
            menu.addItem(hdr)
            for m in discovered.prefix(35) {
                menu.addItem(.actionItem(title: m, checked: m == cur) { onSelect(m) })
            }
            menu.addItem(.separator())
        }
        let hdr = NSMenuItem(title: sectionTitle ?? L("Recommended Models", "常用语音模型"), action: nil, keyEquivalent: "")
        hdr.isEnabled = false
        menu.addItem(hdr)
        for p in presets {
            menu.addItem(.actionItem(title: p.label, checked: p.id == cur) { onSelect(p.id) })
        }
        return menu
    }
}

enum VoiceAutoProbe {
    struct ProbeResult {
        var models: [String] = []
        var voices: [VoiceOption] = []
    }

    static func deriveEndpoints(from speechURL: String) -> (audioVoices: URL?, voices: URL?, models: URL?) {
        let trimmed = speechURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let u = URL(string: trimmed), let scheme = u.scheme, let host = u.host else { return (nil, nil, nil) }
        var path = u.path
        for suffix in ["/audio/speech/", "/audio/speech", "/speech/", "/speech"] {
            if path.lowercased().hasSuffix(suffix) {
                path = String(path.dropLast(suffix.count))
                break
            }
        }
        if path.isEmpty { path = "/v1" }
        var comps = URLComponents()
        comps.scheme = scheme
        comps.host = host
        comps.port = u.port
        func make(_ sub: String) -> URL? {
            var c = comps
            c.path = (path.hasSuffix("/") ? String(path.dropLast()) : path) + sub
            return c.url
        }
        return (make("/audio/voices"), make("/voices"), make("/models"))
    }

    private static func inferGender(rawGender: String?, id: String, name: String) -> String {
        let g = (rawGender ?? "").lowercased()
        if g.contains("female") || g == "f" || g.contains("女") { return "女" }
        if g.contains("male") || g == "m" || g.contains("男") { return "男" }
        let s = (id + " " + name).lowercased()
        if s.contains("female") || s.hasPrefix("zf_") || s.hasPrefix("af_") || s.hasPrefix("bf_") || s.contains("xiaoxiao") || s.contains("xiaoyi") || s.contains("女") {
            return "女"
        }
        if s.contains("male") || s.hasPrefix("zm_") || s.hasPrefix("am_") || s.hasPrefix("bm_") || s.contains("yunxi") || s.contains("yunjian") || s.contains("男") {
            return "男"
        }
        return ""
    }

    static func parseVoicesJSON(_ data: Data) -> [VoiceOption] {
        guard let json = try? JSONSerialization.jsonObject(with: data) else { return [] }
        var rawItems: [Any] = []
        if let arr = json as? [Any] {
            rawItems = arr
        } else if let dict = json as? [String: Any] {
            if let v = dict["voices"] as? [Any] { rawItems = v }
            else if let v = dict["data"] as? [Any] { rawItems = v }
            else if let v = dict["items"] as? [Any] { rawItems = v }
        }
        var out: [VoiceOption] = []
        var seen = Set<String>()
        for item in rawItems {
            if let s = item as? String {
                let id = s.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !id.isEmpty, !seen.contains(id) else { continue }
                seen.insert(id)
                let g = inferGender(rawGender: nil, id: id, name: id)
                out.append(VoiceOption(id: id, name: id, gender: g, category: g.isEmpty ? "探测音色" : "探测 · \(g)声", tag: ""))
            } else if let d = item as? [String: Any] {
                let id = ((d["id"] as? String) ?? (d["style_id"] as? String) ?? (d["voice_id"] as? String) ?? (d["ShortName"] as? String) ?? (d["voice"] as? String) ?? (d["name"] as? String) ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !id.isEmpty, !seen.contains(id) else { continue }
                seen.insert(id)
                let name = ((d["FriendlyName"] as? String) ?? (d["name"] as? String) ?? id).trimmingCharacters(in: .whitespacesAndNewlines)
                let labels = d["labels"] as? [String: Any]
                let rawG = (d["gender"] as? String) ?? (d["Gender"] as? String) ?? (labels?["gender"] as? String)
                let lang = (d["language"] as? String) ?? (d["Locale"] as? String) ?? (labels?["language"] as? String) ?? ""
                let rawCat = (d["category"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let rawTag = (d["tag"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let g = inferGender(rawGender: rawG, id: id, name: name)
                let cat = rawCat.isEmpty ? (g.isEmpty ? "探测音色" : "探测 · \(g)声") : rawCat
                let tag = rawTag.isEmpty ? lang : rawTag
                out.append(VoiceOption(id: id, name: name, gender: g, category: cat, tag: tag))
            }
        }
        return out
    }

    static func parseModelsJSON(_ data: Data) -> [String] {
        guard let json = try? JSONSerialization.jsonObject(with: data) else { return [] }
        var rawItems: [Any] = []
        if let dict = json as? [String: Any] {
            if let d = dict["data"] as? [Any] { rawItems = d }
            else if let m = dict["models"] as? [Any] { rawItems = m }
        } else if let arr = json as? [Any] {
            rawItems = arr
        }
        var all: [String] = []
        var seen = Set<String>()
        for item in rawItems {
            let id: String
            if let s = item as? String { id = s }
            else if let d = item as? [String: Any] { id = (d["id"] as? String) ?? (d["name"] as? String) ?? "" }
            else { continue }
            let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !seen.contains(trimmed) else { continue }
            seen.insert(trimmed)
            all.append(trimmed)
        }
        let keywords = ["tts", "speech", "voice", "audio", "kokoro", "cosy", "moss", "index", "fish", "sovits", "f5", "piper", "bark", "chattts"]
        let ttsFiltered = all.filter { m in
            let l = m.lowercased()
            return keywords.contains { l.contains($0) }
        }
        return ttsFiltered.isEmpty ? Array(all.prefix(35)) : ttsFiltered
    }

    static func probe(speechURL: String, apiKey: String, completion: @escaping (ProbeResult) -> Void) {
        let eps = deriveEndpoints(from: speechURL)
        let session = URLSession(configuration: .ephemeral)
        let group = DispatchGroup()
        let lock = NSLock()
        var voicesA: [VoiceOption] = []
        var voicesB: [VoiceOption] = []
        var models: [String] = []
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)

        func fetch(_ url: URL?, handle: @escaping (Data) -> Void) {
            guard let url else { return }
            group.enter()
            var req = URLRequest(url: url)
            req.httpMethod = "GET"
            req.timeoutInterval = 6
            if !key.isEmpty { req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
            session.dataTask(with: req) { data, resp, _ in
                defer { group.leave() }
                guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode), let data, !data.isEmpty else { return }
                handle(data)
            }.resume()
        }

        fetch(eps.audioVoices) { d in let v = parseVoicesJSON(d); lock.lock(); voicesA = v; lock.unlock() }
        fetch(eps.voices) { d in let v = parseVoicesJSON(d); lock.lock(); voicesB = v; lock.unlock() }
        fetch(eps.models) { d in let m = parseModelsJSON(d); lock.lock(); models = m; lock.unlock() }

        group.notify(queue: .main) {
            session.finishTasksAndInvalidate()
            var mergedVoices = voicesA
            let existing = Set(mergedVoices.map(\.id))
            for v in voicesB where !existing.contains(v.id) { mergedVoices.append(v) }
            completion(ProbeResult(models: models, voices: mergedVoices))
        }
    }
}

enum CLIVoiceProbe {
    struct Result {
        var voices: [VoiceOption] = []
        var featuredIds: [String] = []
        var defaultVoiceId: String = ""
        var errorMessage: String = ""
    }

    private static let disallowedShellChars = CharacterSet(charactersIn: ";|&><`$\n\r")
    private static let ignoredCommands: Set<String> = [
        "say", "/usr/bin/say", "echo", "/bin/echo", "cat", "/bin/cat", "sh", "/bin/sh", "zsh", "/bin/zsh", "bash", "/bin/bash",
    ]

    private static func splitSimpleTokens(_ raw: String) -> [String] {
        var tokens: [String] = []
        var cur = ""
        var quote: Character?
        for ch in raw {
            if let q = quote {
                if ch == q { quote = nil }
                else { cur.append(ch) }
            } else if ch == "\"" || ch == "'" {
                quote = ch
            } else if ch.isWhitespace {
                if !cur.isEmpty { tokens.append(cur); cur = "" }
            } else {
                cur.append(ch)
            }
        }
        if !cur.isEmpty { tokens.append(cur) }
        return tokens
    }

    static func extractDirectExecutable(from command: String) -> (path: String, args: [String])? {
        let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.rangeOfCharacter(from: disallowedShellChars) == nil else { return nil }
        let tokens = splitSimpleTokens(trimmed)
        guard let first = tokens.first, !first.isEmpty else { return nil }
        let expanded = (first as NSString).expandingTildeInPath
        let base = (expanded as NSString).lastPathComponent.lowercased()
        if ignoredCommands.contains(expanded.lowercased()) || ignoredCommands.contains(base) { return nil }
        guard FileManager.default.isExecutableFile(atPath: expanded) else { return nil }
        return (expanded, Array(tokens.dropFirst()))
    }

    static func parseJSON(_ data: Data) -> Result {
        let voices = VoiceAutoProbe.parseVoicesJSON(data)
        var res = Result(voices: voices)
        if let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            res.featuredIds = (dict["featured"] as? [String]) ?? []
            res.defaultVoiceId = ((dict["default_voice"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return res
    }

    static func probe(command: String, sync: Bool = false, completion: @escaping (Result) -> Void) {
        guard let exe = extractDirectExecutable(from: command) else {
            DispatchQueue.main.async { completion(Result()) }
            return
        }
        let timeout: TimeInterval = sync ? 25.0 : 3.0
        DispatchQueue.global(qos: .userInitiated).async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: exe.path)
            p.arguments = exe.args + [sync ? "--sync-voices" : "--list-voices"]
            p.standardInput = FileHandle.nullDevice
            let outPipe = Pipe()
            let errPipe = Pipe()
            p.standardOutput = outPipe
            p.standardError = errPipe

            let doneSem = DispatchSemaphore(value: 0)
            var outData = Data()
            var errData = Data()
            let readGroup = DispatchGroup()
            do {
                try p.run()
            } catch {
                DispatchQueue.main.async {
                    completion(Result(errorMessage: error.localizedDescription))
                }
                return
            }

            readGroup.enter()
            DispatchQueue.global(qos: .utility).async {
                outData = outPipe.fileHandleForReading.readDataToEndOfFile()
                readGroup.leave()
            }
            readGroup.enter()
            DispatchQueue.global(qos: .utility).async {
                errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                readGroup.leave()
            }
            DispatchQueue.global(qos: .utility).async {
                p.waitUntilExit()
                readGroup.wait()
                doneSem.signal()
            }

            if doneSem.wait(timeout: .now() + timeout) == .timedOut {
                p.terminate()
                DispatchQueue.main.async {
                    completion(Result(errorMessage: L("Voice sync timed out", "同步音色超时")))
                }
                return
            }

            var parsed = parseJSON(outData)
            if parsed.voices.isEmpty {
                let snippet = String(decoding: errData.prefix(240), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                if !snippet.isEmpty { parsed.errorMessage = snippet }
            }
            DispatchQueue.main.async { completion(parsed) }
        }
    }
}

enum MiniMaxRegion: String, CaseIterable {
    case cn = "https://api.minimaxi.com/v1/t2a_v2"
    case global = "https://api.minimax.io/v1/t2a_v2"
    var shortTitle: String { L(self == .cn ? "CN · minimaxi" : "Global · .io", self == .cn ? "国内站 minimaxi" : "国际站 minimax.io") }
    var portalURL: URL {
        self == .cn
            ? URL(string: "https://platform.minimaxi.com/user-center/basic-information/interface-key")!
            : URL(string: "https://platform.minimax.io/user-center/basic-information/interface-key")!
    }
    static func from(url: String) -> MiniMaxRegion {
        url.lowercased().contains("minimax.io") ? .global : .cn
    }
}

extension VoiceCatalog {
    static let minimaxVoices: [VoiceOption] = [
        VoiceOption(id: "male-qn-qingse", name: "青涩青年音色", gender: "男", category: "普通话 · 男声", tag: "普通话"),
        VoiceOption(id: "male-qn-jingying", name: "精英青年音色", gender: "男", category: "普通话 · 男声", tag: "普通话"),
        VoiceOption(id: "male-qn-badao", name: "霸道青年音色", gender: "男", category: "普通话 · 男声", tag: "普通话"),
        VoiceOption(id: "male-qn-daxuesheng", name: "青年大学生音色", gender: "男", category: "普通话 · 男声", tag: "普通话"),
        VoiceOption(id: "female-shaonv", name: "少女音色", gender: "女", category: "普通话 · 女声", tag: "普通话"),
        VoiceOption(id: "female-yujie", name: "御姐音色", gender: "女", category: "普通话 · 女声", tag: "普通话"),
        VoiceOption(id: "female-chengshu", name: "成熟女性音色", gender: "女", category: "普通话 · 女声", tag: "普通话"),
        VoiceOption(id: "female-tianmei", name: "甜美女性音色", gender: "女", category: "普通话 · 女声", tag: "普通话"),
        VoiceOption(id: "male-qn-qingse-jingpin", name: "青涩青年音色-beta", gender: "男", category: "普通话 · 男声", tag: "普通话"),
        VoiceOption(id: "male-qn-jingying-jingpin", name: "精英青年音色-beta", gender: "男", category: "普通话 · 男声", tag: "普通话"),
        VoiceOption(id: "male-qn-badao-jingpin", name: "霸道青年音色-beta", gender: "男", category: "普通话 · 男声", tag: "普通话"),
        VoiceOption(id: "male-qn-daxuesheng-jingpin", name: "青年大学生音色-beta", gender: "男", category: "普通话 · 男声", tag: "普通话"),
        VoiceOption(id: "female-shaonv-jingpin", name: "少女音色-beta", gender: "女", category: "普通话 · 女声", tag: "普通话"),
        VoiceOption(id: "female-yujie-jingpin", name: "御姐音色-beta", gender: "女", category: "普通话 · 女声", tag: "普通话"),
        VoiceOption(id: "female-chengshu-jingpin", name: "成熟女性音色-beta", gender: "女", category: "普通话 · 女声", tag: "普通话"),
        VoiceOption(id: "female-tianmei-jingpin", name: "甜美女性音色-beta", gender: "女", category: "普通话 · 女声", tag: "普通话"),
        VoiceOption(id: "clever_boy", name: "聪明男童", gender: "男", category: "普通话 · 童声与特色", tag: "普通话"),
        VoiceOption(id: "cute_boy", name: "可爱男童", gender: "男", category: "普通话 · 童声与特色", tag: "普通话"),
        VoiceOption(id: "lovely_girl", name: "萌萌女童", gender: "女", category: "普通话 · 童声与特色", tag: "普通话"),
        VoiceOption(id: "cartoon_pig", name: "卡通猪小琪", gender: "中", category: "普通话 · 童声与特色", tag: "普通话"),
        VoiceOption(id: "bingjiao_didi", name: "病娇弟弟", gender: "男", category: "普通话 · 男声", tag: "普通话"),
        VoiceOption(id: "junlang_nanyou", name: "俊朗男友", gender: "男", category: "普通话 · 男声", tag: "普通话"),
        VoiceOption(id: "chunzhen_xuedi", name: "纯真学弟", gender: "男", category: "普通话 · 男声", tag: "普通话"),
        VoiceOption(id: "lengdan_xiongzhang", name: "冷淡学长", gender: "男", category: "普通话 · 男声", tag: "普通话"),
        VoiceOption(id: "badao_shaoye", name: "霸道少爷", gender: "男", category: "普通话 · 男声", tag: "普通话"),
        VoiceOption(id: "tianxin_xiaoling", name: "甜心小玲", gender: "女", category: "普通话 · 女声", tag: "普通话"),
        VoiceOption(id: "qiaopi_mengmei", name: "俏皮萌妹", gender: "女", category: "普通话 · 女声", tag: "普通话"),
        VoiceOption(id: "wumei_yujie", name: "妩媚御姐", gender: "女", category: "普通话 · 女声", tag: "普通话"),
        VoiceOption(id: "diadia_xuemei", name: "嗲嗲学妹", gender: "女", category: "普通话 · 女声", tag: "普通话"),
        VoiceOption(id: "danya_xuejie", name: "淡雅学姐", gender: "女", category: "普通话 · 女声", tag: "普通话"),
        VoiceOption(id: "Chinese (Mandarin)_Reliable_Executive", name: "沉稳高管", gender: "男", category: "普通话 · 男声", tag: "普通话"),
        VoiceOption(id: "Chinese (Mandarin)_News_Anchor", name: "新闻女声", gender: "女", category: "普通话 · 女声", tag: "普通话"),
        VoiceOption(id: "Chinese (Mandarin)_Mature_Woman", name: "傲娇御姐", gender: "女", category: "普通话 · 女声", tag: "普通话"),
        VoiceOption(id: "Chinese (Mandarin)_Unrestrained_Young_Man", name: "不羁青年", gender: "男", category: "普通话 · 男声", tag: "普通话"),
        VoiceOption(id: "Arrogant_Miss", name: "嚣张小姐", gender: "女", category: "普通话 · 女声", tag: "普通话"),
        VoiceOption(id: "Robot_Armor", name: "机械战甲", gender: "中", category: "普通话 · 童声与特色", tag: "普通话"),
        VoiceOption(id: "Chinese (Mandarin)_Kind-hearted_Antie", name: "热心大婶", gender: "女", category: "普通话 · 女声", tag: "普通话"),
        VoiceOption(id: "Chinese (Mandarin)_HK_Flight_Attendant", name: "港普空姐", gender: "女", category: "普通话 · 女声", tag: "普通话"),
        VoiceOption(id: "Chinese (Mandarin)_Humorous_Elder", name: "搞笑大爷", gender: "男", category: "普通话 · 男声", tag: "普通话"),
        VoiceOption(id: "Chinese (Mandarin)_Gentleman", name: "温润男声", gender: "男", category: "普通话 · 男声", tag: "普通话"),
        VoiceOption(id: "Chinese (Mandarin)_Warm_Bestie", name: "温暖闺蜜", gender: "女", category: "普通话 · 女声", tag: "普通话"),
        VoiceOption(id: "Chinese (Mandarin)_Male_Announcer", name: "播报男声", gender: "男", category: "普通话 · 男声", tag: "普通话"),
        VoiceOption(id: "Chinese (Mandarin)_Sweet_Lady", name: "甜美女声", gender: "女", category: "普通话 · 女声", tag: "普通话"),
        VoiceOption(id: "Chinese (Mandarin)_Southern_Young_Man", name: "南方小哥", gender: "男", category: "普通话 · 男声", tag: "普通话"),
        VoiceOption(id: "Chinese (Mandarin)_Wise_Women", name: "阅历姐姐", gender: "女", category: "普通话 · 女声", tag: "普通话"),
        VoiceOption(id: "Chinese (Mandarin)_Gentle_Youth", name: "温润青年", gender: "男", category: "普通话 · 男声", tag: "普通话"),
        VoiceOption(id: "Chinese (Mandarin)_Warm_Girl", name: "温暖少女", gender: "女", category: "普通话 · 女声", tag: "普通话"),
        VoiceOption(id: "Chinese (Mandarin)_Kind-hearted_Elder", name: "花甲奶奶", gender: "女", category: "普通话 · 女声", tag: "普通话"),
        VoiceOption(id: "Chinese (Mandarin)_Cute_Spirit", name: "憨憨萌兽", gender: "男", category: "普通话 · 童声与特色", tag: "普通话"),
        VoiceOption(id: "Chinese (Mandarin)_Radio_Host", name: "电台男主播", gender: "男", category: "普通话 · 男声", tag: "普通话"),
        VoiceOption(id: "Chinese (Mandarin)_Lyrical_Voice", name: "抒情男声", gender: "男", category: "普通话 · 男声", tag: "普通话"),
        VoiceOption(id: "Chinese (Mandarin)_Straightforward_Boy", name: "率真弟弟", gender: "男", category: "普通话 · 男声", tag: "普通话"),
        VoiceOption(id: "Chinese (Mandarin)_Sincere_Adult", name: "真诚青年", gender: "男", category: "普通话 · 男声", tag: "普通话"),
        VoiceOption(id: "Chinese (Mandarin)_Gentle_Senior", name: "温柔学姐", gender: "女", category: "普通话 · 女声", tag: "普通话"),
        VoiceOption(id: "Chinese (Mandarin)_Stubborn_Friend", name: "嘴硬竹马", gender: "男", category: "普通话 · 男声", tag: "普通话"),
        VoiceOption(id: "Chinese (Mandarin)_Crisp_Girl", name: "清脆少女", gender: "女", category: "普通话 · 女声", tag: "普通话"),
        VoiceOption(id: "Chinese (Mandarin)_Pure-hearted_Boy", name: "清澈邻家弟弟", gender: "男", category: "普通话 · 男声", tag: "普通话"),
        VoiceOption(id: "Chinese (Mandarin)_Soft_Girl", name: "柔和少女", gender: "女", category: "普通话 · 女声", tag: "普通话"),
        VoiceOption(id: "Cantonese_ProfessionalHost（F)", name: "专业女主持", gender: "女", category: "中文粤语 · 男女声", tag: "粤语"),
        VoiceOption(id: "Cantonese_GentleLady", name: "温柔女声", gender: "女", category: "中文粤语 · 男女声", tag: "粤语"),
        VoiceOption(id: "Cantonese_ProfessionalHost（M)", name: "专业男主持", gender: "男", category: "中文粤语 · 男女声", tag: "粤语"),
        VoiceOption(id: "Cantonese_PlayfulMan", name: "活泼男声", gender: "男", category: "中文粤语 · 男女声", tag: "粤语"),
        VoiceOption(id: "Cantonese_CuteGirl", name: "可爱女孩", gender: "女", category: "中文粤语 · 男女声", tag: "粤语"),
        VoiceOption(id: "Cantonese_KindWoman", name: "善良女声", gender: "女", category: "中文粤语 · 男女声", tag: "粤语"),
        VoiceOption(id: "Santa_Claus", name: "Santa Claus", gender: "中", category: "英语音色 · 男女声", tag: "英语"),
        VoiceOption(id: "Grinch", name: "Grinch", gender: "中", category: "英语音色 · 男女声", tag: "英语"),
        VoiceOption(id: "Rudolph", name: "Rudolph", gender: "中", category: "英语音色 · 男女声", tag: "英语"),
        VoiceOption(id: "Arnold", name: "Arnold", gender: "中", category: "英语音色 · 男女声", tag: "英语"),
        VoiceOption(id: "Charming_Santa", name: "Charming Santa", gender: "中", category: "英语音色 · 男女声", tag: "英语"),
        VoiceOption(id: "Charming_Lady", name: "Charming Lady", gender: "女", category: "英语音色 · 女声", tag: "英语"),
        VoiceOption(id: "Sweet_Girl", name: "Sweet Girl", gender: "女", category: "英语音色 · 女声", tag: "英语"),
        VoiceOption(id: "Cute_Elf", name: "Cute Elf", gender: "中", category: "英语音色 · 男女声", tag: "英语"),
        VoiceOption(id: "Attractive_Girl", name: "Attractive Girl", gender: "女", category: "英语音色 · 女声", tag: "英语"),
        VoiceOption(id: "Serene_Woman", name: "Serene Woman", gender: "女", category: "英语音色 · 女声", tag: "英语"),
        VoiceOption(id: "English_Trustworthy_Man", name: "Trustworthy Man", gender: "男", category: "英语音色 · 男声", tag: "英语"),
        VoiceOption(id: "English_Graceful_Lady", name: "Graceful Lady", gender: "女", category: "英语音色 · 女声", tag: "英语"),
        VoiceOption(id: "English_Aussie_Bloke", name: "Aussie Bloke", gender: "男", category: "英语音色 · 男声", tag: "英语"),
        VoiceOption(id: "English_Whispering_girl", name: "Whispering girl", gender: "女", category: "英语音色 · 女声", tag: "英语"),
        VoiceOption(id: "English_Diligent_Man", name: "Diligent Man", gender: "男", category: "英语音色 · 男声", tag: "英语"),
        VoiceOption(id: "English_Gentle-voiced_man", name: "Gentle-voiced man", gender: "男", category: "英语音色 · 男声", tag: "英语"),
        VoiceOption(id: "Japanese_IntellectualSenior", name: "Intellectual Senior", gender: "中", category: "亚洲多语种 · 通用声", tag: "日语"),
        VoiceOption(id: "Japanese_DecisivePrincess", name: "Decisive Princess", gender: "女", category: "亚洲多语种 · 女声", tag: "日语"),
        VoiceOption(id: "Japanese_LoyalKnight", name: "Loyal Knight", gender: "男", category: "亚洲多语种 · 男声", tag: "日语"),
        VoiceOption(id: "Japanese_DominantMan", name: "Dominant Man", gender: "男", category: "亚洲多语种 · 男声", tag: "日语"),
        VoiceOption(id: "Japanese_SeriousCommander", name: "Serious Commander", gender: "男", category: "亚洲多语种 · 男声", tag: "日语"),
        VoiceOption(id: "Japanese_ColdQueen", name: "Cold Queen", gender: "女", category: "亚洲多语种 · 女声", tag: "日语"),
        VoiceOption(id: "Japanese_DependableWoman", name: "Dependable Woman", gender: "女", category: "亚洲多语种 · 女声", tag: "日语"),
        VoiceOption(id: "Japanese_GentleButler", name: "Gentle Butler", gender: "中", category: "亚洲多语种 · 通用声", tag: "日语"),
        VoiceOption(id: "Japanese_KindLady", name: "Kind Lady", gender: "女", category: "亚洲多语种 · 女声", tag: "日语"),
        VoiceOption(id: "Japanese_CalmLady", name: "Calm Lady", gender: "女", category: "亚洲多语种 · 女声", tag: "日语"),
        VoiceOption(id: "Japanese_OptimisticYouth", name: "Optimistic Youth", gender: "中", category: "亚洲多语种 · 通用声", tag: "日语"),
        VoiceOption(id: "Japanese_GenerousIzakayaOwner", name: "Generous Izakaya Owner", gender: "中", category: "亚洲多语种 · 通用声", tag: "日语"),
        VoiceOption(id: "Japanese_SportyStudent", name: "Sporty Student", gender: "中", category: "亚洲多语种 · 通用声", tag: "日语"),
        VoiceOption(id: "Japanese_InnocentBoy", name: "Innocent Boy", gender: "男", category: "亚洲多语种 · 男声", tag: "日语"),
        VoiceOption(id: "Japanese_GracefulMaiden", name: "Graceful Maiden", gender: "中", category: "亚洲多语种 · 通用声", tag: "日语"),
        VoiceOption(id: "Korean_SweetGirl", name: "Sweet Girl", gender: "女", category: "亚洲多语种 · 女声", tag: "韩语"),
        VoiceOption(id: "Korean_CheerfulBoyfriend", name: "Cheerful Boyfriend", gender: "男", category: "亚洲多语种 · 男声", tag: "韩语"),
        VoiceOption(id: "Korean_EnchantingSister", name: "Enchanting Sister", gender: "女", category: "亚洲多语种 · 女声", tag: "韩语"),
        VoiceOption(id: "Korean_ShyGirl", name: "Shy Girl", gender: "女", category: "亚洲多语种 · 女声", tag: "韩语"),
        VoiceOption(id: "Korean_ReliableSister", name: "Reliable Sister", gender: "女", category: "亚洲多语种 · 女声", tag: "韩语"),
        VoiceOption(id: "Korean_StrictBoss", name: "Strict Boss", gender: "中", category: "亚洲多语种 · 通用声", tag: "韩语"),
        VoiceOption(id: "Korean_SassyGirl", name: "Sassy Girl", gender: "女", category: "亚洲多语种 · 女声", tag: "韩语"),
        VoiceOption(id: "Korean_ChildhoodFriendGirl", name: "Childhood Friend Girl", gender: "女", category: "亚洲多语种 · 女声", tag: "韩语"),
        VoiceOption(id: "Korean_PlayboyCharmer", name: "Playboy Charmer", gender: "男", category: "亚洲多语种 · 男声", tag: "韩语"),
        VoiceOption(id: "Korean_ElegantPrincess", name: "Elegant Princess", gender: "女", category: "亚洲多语种 · 女声", tag: "韩语"),
        VoiceOption(id: "Korean_BraveFemaleWarrior", name: "Brave Female Warrior", gender: "女", category: "亚洲多语种 · 女声", tag: "韩语"),
        VoiceOption(id: "Korean_BraveYouth", name: "Brave Youth", gender: "中", category: "亚洲多语种 · 通用声", tag: "韩语"),
        VoiceOption(id: "Korean_CalmLady", name: "Calm Lady", gender: "女", category: "亚洲多语种 · 女声", tag: "韩语"),
        VoiceOption(id: "Korean_EnthusiasticTeen", name: "Enthusiastic Teen", gender: "中", category: "亚洲多语种 · 通用声", tag: "韩语"),
        VoiceOption(id: "Korean_SoothingLady", name: "Soothing Lady", gender: "女", category: "亚洲多语种 · 女声", tag: "韩语"),
        VoiceOption(id: "Korean_IntellectualSenior", name: "Intellectual Senior", gender: "中", category: "亚洲多语种 · 通用声", tag: "韩语"),
        VoiceOption(id: "Korean_LonelyWarrior", name: "Lonely Warrior", gender: "中", category: "亚洲多语种 · 通用声", tag: "韩语"),
        VoiceOption(id: "Korean_MatureLady", name: "Mature Lady", gender: "女", category: "亚洲多语种 · 女声", tag: "韩语"),
        VoiceOption(id: "Korean_InnocentBoy", name: "Innocent Boy", gender: "男", category: "亚洲多语种 · 男声", tag: "韩语"),
        VoiceOption(id: "Korean_CharmingSister", name: "Charming Sister", gender: "女", category: "亚洲多语种 · 女声", tag: "韩语"),
        VoiceOption(id: "Korean_AthleticStudent", name: "Athletic Student", gender: "中", category: "亚洲多语种 · 通用声", tag: "韩语"),
        VoiceOption(id: "Korean_BraveAdventurer", name: "Brave Adventurer", gender: "中", category: "亚洲多语种 · 通用声", tag: "韩语"),
        VoiceOption(id: "Korean_CalmGentleman", name: "Calm Gentleman", gender: "男", category: "亚洲多语种 · 男声", tag: "韩语"),
        VoiceOption(id: "Korean_WiseElf", name: "Wise Elf", gender: "中", category: "亚洲多语种 · 通用声", tag: "韩语"),
        VoiceOption(id: "Korean_CheerfulCoolJunior", name: "Cheerful Cool Junior", gender: "中", category: "亚洲多语种 · 通用声", tag: "韩语"),
        VoiceOption(id: "Korean_DecisiveQueen", name: "Decisive Queen", gender: "女", category: "亚洲多语种 · 女声", tag: "韩语"),
        VoiceOption(id: "Korean_ColdYoungMan", name: "Cold Young Man", gender: "男", category: "亚洲多语种 · 男声", tag: "韩语"),
        VoiceOption(id: "Korean_MysteriousGirl", name: "Mysterious Girl", gender: "女", category: "亚洲多语种 · 女声", tag: "韩语"),
        VoiceOption(id: "Korean_QuirkyGirl", name: "Quirky Girl", gender: "女", category: "亚洲多语种 · 女声", tag: "韩语"),
        VoiceOption(id: "Korean_ConsiderateSenior", name: "Considerate Senior", gender: "中", category: "亚洲多语种 · 通用声", tag: "韩语"),
        VoiceOption(id: "Korean_CheerfulLittleSister", name: "Cheerful Little Sister", gender: "女", category: "亚洲多语种 · 女声", tag: "韩语"),
        VoiceOption(id: "Korean_DominantMan", name: "Dominant Man", gender: "男", category: "亚洲多语种 · 男声", tag: "韩语"),
        VoiceOption(id: "Korean_AirheadedGirl", name: "Airheaded Girl", gender: "女", category: "亚洲多语种 · 女声", tag: "韩语"),
        VoiceOption(id: "Korean_ReliableYouth", name: "Reliable Youth", gender: "中", category: "亚洲多语种 · 通用声", tag: "韩语"),
        VoiceOption(id: "Korean_FriendlyBigSister", name: "Friendly Big Sister", gender: "女", category: "亚洲多语种 · 女声", tag: "韩语"),
        VoiceOption(id: "Korean_GentleBoss", name: "Gentle Boss", gender: "中", category: "亚洲多语种 · 通用声", tag: "韩语"),
        VoiceOption(id: "Korean_ColdGirl", name: "Cold Girl", gender: "女", category: "亚洲多语种 · 女声", tag: "韩语"),
        VoiceOption(id: "Korean_HaughtyLady", name: "Haughty Lady", gender: "女", category: "亚洲多语种 · 女声", tag: "韩语"),
        VoiceOption(id: "Korean_CharmingElderSister", name: "Charming Elder Sister", gender: "女", category: "亚洲多语种 · 女声", tag: "韩语"),
        VoiceOption(id: "Korean_IntellectualMan", name: "Intellectual Man", gender: "男", category: "亚洲多语种 · 男声", tag: "韩语"),
        VoiceOption(id: "Korean_CaringWoman", name: "Caring Woman", gender: "女", category: "亚洲多语种 · 女声", tag: "韩语"),
        VoiceOption(id: "Korean_WiseTeacher", name: "Wise Teacher", gender: "中", category: "亚洲多语种 · 通用声", tag: "韩语"),
        VoiceOption(id: "Korean_ConfidentBoss", name: "Confident Boss", gender: "中", category: "亚洲多语种 · 通用声", tag: "韩语"),
        VoiceOption(id: "Korean_AthleticGirl", name: "Athletic Girl", gender: "女", category: "亚洲多语种 · 女声", tag: "韩语"),
        VoiceOption(id: "Korean_PossessiveMan", name: "Possessive Man", gender: "男", category: "亚洲多语种 · 男声", tag: "韩语"),
        VoiceOption(id: "Korean_GentleWoman", name: "Gentle Woman", gender: "女", category: "亚洲多语种 · 女声", tag: "韩语"),
        VoiceOption(id: "Korean_CockyGuy", name: "Cocky Guy", gender: "男", category: "亚洲多语种 · 男声", tag: "韩语"),
        VoiceOption(id: "Korean_ThoughtfulWoman", name: "Thoughtful Woman", gender: "女", category: "亚洲多语种 · 女声", tag: "韩语"),
        VoiceOption(id: "Korean_OptimisticYouth", name: "Optimistic Youth", gender: "中", category: "亚洲多语种 · 通用声", tag: "韩语"),
        VoiceOption(id: "Spanish_SereneWoman", name: "Serene Woman", gender: "女", category: "欧美多语种 · 女声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_MaturePartner", name: "Mature Partner", gender: "中", category: "欧美多语种 · 通用声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_CaptivatingStoryteller", name: "Captivating Storyteller", gender: "中", category: "欧美多语种 · 通用声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_Narrator", name: "Narrator", gender: "中", category: "欧美多语种 · 通用声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_WiseScholar", name: "Wise Scholar", gender: "中", category: "欧美多语种 · 通用声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_Kind-heartedGirl", name: "Kind-hearted Girl", gender: "女", category: "欧美多语种 · 女声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_DeterminedManager", name: "Determined Manager", gender: "男", category: "欧美多语种 · 男声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_BossyLeader", name: "Bossy Leader", gender: "中", category: "欧美多语种 · 通用声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_ReservedYoungMan", name: "Reserved Young Man", gender: "男", category: "欧美多语种 · 男声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_ConfidentWoman", name: "Confident Woman", gender: "女", category: "欧美多语种 · 女声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_ThoughtfulMan", name: "Thoughtful Man", gender: "男", category: "欧美多语种 · 男声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_Strong-WilledBoy", name: "Strong-willed Boy", gender: "男", category: "欧美多语种 · 男声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_SophisticatedLady", name: "Sophisticated Lady", gender: "女", category: "欧美多语种 · 女声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_RationalMan", name: "Rational Man", gender: "男", category: "欧美多语种 · 男声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_AnimeCharacter", name: "Anime Character", gender: "中", category: "欧美多语种 · 通用声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_Deep-tonedMan", name: "Deep-toned Man", gender: "男", category: "欧美多语种 · 男声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_Fussyhostess", name: "Fussy hostess", gender: "中", category: "欧美多语种 · 通用声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_SincereTeen", name: "Sincere Teen", gender: "中", category: "欧美多语种 · 通用声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_FrankLady", name: "Frank Lady", gender: "女", category: "欧美多语种 · 女声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_Comedian", name: "Comedian", gender: "中", category: "欧美多语种 · 通用声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_Debator", name: "Debator", gender: "中", category: "欧美多语种 · 通用声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_ToughBoss", name: "Tough Boss", gender: "中", category: "欧美多语种 · 通用声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_Wiselady", name: "Wise Lady", gender: "女", category: "欧美多语种 · 女声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_Steadymentor", name: "Steady Mentor", gender: "中", category: "欧美多语种 · 通用声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_Jovialman", name: "Jovial Man", gender: "男", category: "欧美多语种 · 男声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_SantaClaus", name: "Santa Claus", gender: "中", category: "欧美多语种 · 通用声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_Rudolph", name: "Rudolph", gender: "中", category: "欧美多语种 · 通用声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_Intonategirl", name: "Intonate Girl", gender: "女", category: "欧美多语种 · 女声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_Arnold", name: "Arnold", gender: "中", category: "欧美多语种 · 通用声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_Ghost", name: "Ghost", gender: "中", category: "欧美多语种 · 通用声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_HumorousElder", name: "Humorous Elder", gender: "男", category: "欧美多语种 · 男声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_EnergeticBoy", name: "Energetic Boy", gender: "男", category: "欧美多语种 · 男声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_WhimsicalGirl", name: "Whimsical Girl", gender: "女", category: "欧美多语种 · 女声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_StrictBoss", name: "Strict Boss", gender: "中", category: "欧美多语种 · 通用声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_ReliableMan", name: "Reliable Man", gender: "男", category: "欧美多语种 · 男声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_SereneElder", name: "Serene Elder", gender: "男", category: "欧美多语种 · 男声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_AngryMan", name: "Angry Man", gender: "男", category: "欧美多语种 · 男声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_AssertiveQueen", name: "Assertive Queen", gender: "女", category: "欧美多语种 · 女声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_CaringGirlfriend", name: "Caring Girlfriend", gender: "女", category: "欧美多语种 · 女声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_PowerfulSoldier", name: "Powerful Soldier", gender: "中", category: "欧美多语种 · 通用声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_PassionateWarrior", name: "Passionate Warrior", gender: "中", category: "欧美多语种 · 通用声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_ChattyGirl", name: "Chatty Girl", gender: "女", category: "欧美多语种 · 女声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_RomanticHusband", name: "Romantic Husband", gender: "男", category: "欧美多语种 · 男声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_CompellingGirl", name: "Compelling Girl", gender: "女", category: "欧美多语种 · 女声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_PowerfulVeteran", name: "Powerful Veteran", gender: "中", category: "欧美多语种 · 通用声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_SensibleManager", name: "Sensible Manager", gender: "男", category: "欧美多语种 · 男声", tag: "西班牙语"),
        VoiceOption(id: "Spanish_ThoughtfulLady", name: "Thoughtful Lady", gender: "女", category: "欧美多语种 · 女声", tag: "西班牙语"),
        VoiceOption(id: "Portuguese_SentimentalLady", name: "Sentimental Lady", gender: "女", category: "欧美多语种 · 女声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_BossyLeader", name: "Bossy Leader", gender: "中", category: "欧美多语种 · 通用声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_Wiselady", name: "Wise lady", gender: "女", category: "欧美多语种 · 女声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_Strong-WilledBoy", name: "Strong-willed Boy", gender: "男", category: "欧美多语种 · 男声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_Deep-VoicedGentleman", name: "Deep-voiced Gentleman", gender: "男", category: "欧美多语种 · 男声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_UpsetGirl", name: "Upset Girl", gender: "女", category: "欧美多语种 · 女声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_PassionateWarrior", name: "Passionate Warrior", gender: "中", category: "欧美多语种 · 通用声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_AnimeCharacter", name: "Anime Character", gender: "中", category: "欧美多语种 · 通用声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_ConfidentWoman", name: "Confident Woman", gender: "女", category: "欧美多语种 · 女声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_AngryMan", name: "Angry Man", gender: "男", category: "欧美多语种 · 男声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_CaptivatingStoryteller", name: "Captivating Storyteller", gender: "中", category: "欧美多语种 · 通用声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_Godfather", name: "Godfather", gender: "男", category: "欧美多语种 · 男声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_ReservedYoungMan", name: "Reserved Young Man", gender: "男", category: "欧美多语种 · 男声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_SmartYoungGirl", name: "Smart Young Girl", gender: "女", category: "欧美多语种 · 女声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_Kind-heartedGirl", name: "Kind-hearted Girl", gender: "女", category: "欧美多语种 · 女声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_Pompouslady", name: "Pompous lady", gender: "女", category: "欧美多语种 · 女声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_Grinch", name: "Grinch", gender: "中", category: "欧美多语种 · 通用声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_Debator", name: "Debator", gender: "中", category: "欧美多语种 · 通用声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_SweetGirl", name: "Sweet Girl", gender: "女", category: "欧美多语种 · 女声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_AttractiveGirl", name: "Attractive Girl", gender: "女", category: "欧美多语种 · 女声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_ThoughtfulMan", name: "Thoughtful Man", gender: "男", category: "欧美多语种 · 男声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_PlayfulGirl", name: "Playful Girl", gender: "女", category: "欧美多语种 · 女声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_GorgeousLady", name: "Gorgeous Lady", gender: "女", category: "欧美多语种 · 女声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_LovelyLady", name: "Lovely Lady", gender: "女", category: "欧美多语种 · 女声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_SereneWoman", name: "Serene Woman", gender: "女", category: "欧美多语种 · 女声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_SadTeen", name: "Sad Teen", gender: "中", category: "欧美多语种 · 通用声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_MaturePartner", name: "Mature Partner", gender: "中", category: "欧美多语种 · 通用声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_Comedian", name: "Comedian", gender: "中", category: "欧美多语种 · 通用声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_NaughtySchoolgirl", name: "Naughty Schoolgirl", gender: "女", category: "欧美多语种 · 女声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_Narrator", name: "Narrator", gender: "中", category: "欧美多语种 · 通用声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_ToughBoss", name: "Tough Boss", gender: "中", category: "欧美多语种 · 通用声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_Fussyhostess", name: "Fussy hostess", gender: "中", category: "欧美多语种 · 通用声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_Dramatist", name: "Dramatist", gender: "中", category: "欧美多语种 · 通用声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_Steadymentor", name: "Steady Mentor", gender: "中", category: "欧美多语种 · 通用声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_Jovialman", name: "Jovial Man", gender: "男", category: "欧美多语种 · 男声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_CharmingQueen", name: "Charming Queen", gender: "女", category: "欧美多语种 · 女声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_SantaClaus", name: "Santa Claus", gender: "中", category: "欧美多语种 · 通用声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_Rudolph", name: "Rudolph", gender: "中", category: "欧美多语种 · 通用声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_Arnold", name: "Arnold", gender: "中", category: "欧美多语种 · 通用声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_CharmingSanta", name: "Charming Santa", gender: "中", category: "欧美多语种 · 通用声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_CharmingLady", name: "Charming Lady", gender: "女", category: "欧美多语种 · 女声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_Ghost", name: "Ghost", gender: "中", category: "欧美多语种 · 通用声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_HumorousElder", name: "Humorous Elder", gender: "男", category: "欧美多语种 · 男声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_CalmLeader", name: "Calm Leader", gender: "中", category: "欧美多语种 · 通用声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_GentleTeacher", name: "Gentle Teacher", gender: "中", category: "欧美多语种 · 通用声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_EnergeticBoy", name: "Energetic Boy", gender: "男", category: "欧美多语种 · 男声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_ReliableMan", name: "Reliable Man", gender: "男", category: "欧美多语种 · 男声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_SereneElder", name: "Serene Elder", gender: "男", category: "欧美多语种 · 男声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_GrimReaper", name: "Grim Reaper", gender: "中", category: "欧美多语种 · 通用声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_AssertiveQueen", name: "Assertive Queen", gender: "女", category: "欧美多语种 · 女声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_WhimsicalGirl", name: "Whimsical Girl", gender: "女", category: "欧美多语种 · 女声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_StressedLady", name: "Stressed Lady", gender: "女", category: "欧美多语种 · 女声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_FriendlyNeighbor", name: "Friendly Neighbor", gender: "中", category: "欧美多语种 · 通用声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_CaringGirlfriend", name: "Caring Girlfriend", gender: "女", category: "欧美多语种 · 女声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_PowerfulSoldier", name: "Powerful Soldier", gender: "中", category: "欧美多语种 · 通用声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_FascinatingBoy", name: "Fascinating Boy", gender: "男", category: "欧美多语种 · 男声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_RomanticHusband", name: "Romantic Husband", gender: "男", category: "欧美多语种 · 男声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_StrictBoss", name: "Strict Boss", gender: "中", category: "欧美多语种 · 通用声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_InspiringLady", name: "Inspiring Lady", gender: "女", category: "欧美多语种 · 女声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_PlayfulSpirit", name: "Playful Spirit", gender: "中", category: "欧美多语种 · 通用声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_ElegantGirl", name: "Elegant Girl", gender: "女", category: "欧美多语种 · 女声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_CompellingGirl", name: "Compelling Girl", gender: "女", category: "欧美多语种 · 女声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_PowerfulVeteran", name: "Powerful Veteran", gender: "中", category: "欧美多语种 · 通用声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_SensibleManager", name: "Sensible Manager", gender: "男", category: "欧美多语种 · 男声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_ThoughtfulLady", name: "Thoughtful Lady", gender: "女", category: "欧美多语种 · 女声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_TheatricalActor", name: "Theatrical Actor", gender: "中", category: "欧美多语种 · 通用声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_FragileBoy", name: "Fragile Boy", gender: "男", category: "欧美多语种 · 男声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_ChattyGirl", name: "Chatty Girl", gender: "女", category: "欧美多语种 · 女声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_Conscientiousinstructor", name: "Conscientious Instructor", gender: "中", category: "欧美多语种 · 通用声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_RationalMan", name: "Rational Man", gender: "男", category: "欧美多语种 · 男声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_WiseScholar", name: "Wise Scholar", gender: "中", category: "欧美多语种 · 通用声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_FrankLady", name: "Frank Lady", gender: "女", category: "欧美多语种 · 女声", tag: "葡萄牙语"),
        VoiceOption(id: "Portuguese_DeterminedManager", name: "Determined Manager", gender: "男", category: "欧美多语种 · 男声", tag: "葡萄牙语"),
        VoiceOption(id: "French_Male_Speech_New", name: "Level-Headed Man", gender: "男", category: "欧美多语种 · 男声", tag: "法语"),
        VoiceOption(id: "French_Female_News Anchor", name: "Patient Female Presenter", gender: "女", category: "欧美多语种 · 女声", tag: "法语"),
        VoiceOption(id: "French_CasualMan", name: "Casual Man", gender: "男", category: "欧美多语种 · 男声", tag: "法语"),
        VoiceOption(id: "French_MovieLeadFemale", name: "Movie Lead Female", gender: "女", category: "欧美多语种 · 女声", tag: "法语"),
        VoiceOption(id: "French_FemaleAnchor", name: "Female Anchor", gender: "女", category: "欧美多语种 · 女声", tag: "法语"),
        VoiceOption(id: "French_MaleNarrator", name: "Male Narrator", gender: "男", category: "欧美多语种 · 男声", tag: "法语"),
        VoiceOption(id: "Indonesian_SweetGirl", name: "Sweet Girl", gender: "女", category: "亚洲多语种 · 女声", tag: "印尼语"),
        VoiceOption(id: "Indonesian_ReservedYoungMan", name: "Reserved Young Man", gender: "男", category: "亚洲多语种 · 男声", tag: "印尼语"),
        VoiceOption(id: "Indonesian_CharmingGirl", name: "Charming Girl", gender: "女", category: "亚洲多语种 · 女声", tag: "印尼语"),
        VoiceOption(id: "Indonesian_CalmWoman", name: "Calm Woman", gender: "女", category: "亚洲多语种 · 女声", tag: "印尼语"),
        VoiceOption(id: "Indonesian_ConfidentWoman", name: "Confident Woman", gender: "女", category: "亚洲多语种 · 女声", tag: "印尼语"),
        VoiceOption(id: "Indonesian_CaringMan", name: "Caring Man", gender: "男", category: "亚洲多语种 · 男声", tag: "印尼语"),
        VoiceOption(id: "Indonesian_BossyLeader", name: "Bossy Leader", gender: "中", category: "亚洲多语种 · 通用声", tag: "印尼语"),
        VoiceOption(id: "Indonesian_DeterminedBoy", name: "Determined Boy", gender: "男", category: "亚洲多语种 · 男声", tag: "印尼语"),
        VoiceOption(id: "Indonesian_GentleGirl", name: "Gentle Girl", gender: "女", category: "亚洲多语种 · 女声", tag: "印尼语"),
        VoiceOption(id: "German_FriendlyMan", name: "Friendly Man", gender: "男", category: "欧美多语种 · 男声", tag: "德语"),
        VoiceOption(id: "German_SweetLady", name: "Sweet Lady", gender: "女", category: "欧美多语种 · 女声", tag: "德语"),
        VoiceOption(id: "German_PlayfulMan", name: "Playful Man", gender: "男", category: "欧美多语种 · 男声", tag: "德语"),
        VoiceOption(id: "Russian_HandsomeChildhoodFriend", name: "Handsome Childhood Friend", gender: "中", category: "欧美多语种 · 通用声", tag: "俄语"),
        VoiceOption(id: "Russian_BrightHeroine", name: "Bright Queen", gender: "女", category: "欧美多语种 · 女声", tag: "俄语"),
        VoiceOption(id: "Russian_AmbitiousWoman", name: "Ambitious Woman", gender: "女", category: "欧美多语种 · 女声", tag: "俄语"),
        VoiceOption(id: "Russian_ReliableMan", name: "Reliable Man", gender: "男", category: "欧美多语种 · 男声", tag: "俄语"),
        VoiceOption(id: "Russian_CrazyQueen", name: "Crazy Girl", gender: "女", category: "欧美多语种 · 女声", tag: "俄语"),
        VoiceOption(id: "Russian_PessimisticGirl", name: "Pessimistic Girl", gender: "女", category: "欧美多语种 · 女声", tag: "俄语"),
        VoiceOption(id: "Russian_AttractiveGuy", name: "Attractive Guy", gender: "男", category: "欧美多语种 · 男声", tag: "俄语"),
        VoiceOption(id: "Russian_Bad-temperedBoy", name: "Bad-tempered Boy", gender: "男", category: "欧美多语种 · 男声", tag: "俄语"),
        VoiceOption(id: "Italian_BraveHeroine", name: "Brave Heroine", gender: "中", category: "欧美多语种 · 通用声", tag: "意大利语"),
        VoiceOption(id: "Italian_Narrator", name: "Narrator", gender: "中", category: "欧美多语种 · 通用声", tag: "意大利语"),
        VoiceOption(id: "Italian_WanderingSorcerer", name: "Wandering Sorcerer", gender: "中", category: "欧美多语种 · 通用声", tag: "意大利语"),
        VoiceOption(id: "Italian_DiligentLeader", name: "Diligent Leader", gender: "中", category: "欧美多语种 · 通用声", tag: "意大利语"),
        VoiceOption(id: "Arabic_CalmWoman", name: "Calm Woman", gender: "女", category: "亚洲多语种 · 女声", tag: "阿拉伯语"),
        VoiceOption(id: "Arabic_FriendlyGuy", name: "Friendly Guy", gender: "男", category: "亚洲多语种 · 男声", tag: "阿拉伯语"),
        VoiceOption(id: "Turkish_CalmWoman", name: "Calm Woman", gender: "女", category: "欧美多语种 · 女声", tag: "土耳其语"),
        VoiceOption(id: "Turkish_Trustworthyman", name: "Trustworthy man", gender: "男", category: "欧美多语种 · 男声", tag: "土耳其语"),
        VoiceOption(id: "Ukrainian_CalmWoman", name: "Calm Woman", gender: "女", category: "欧美多语种 · 女声", tag: "乌克兰语"),
        VoiceOption(id: "Ukrainian_WiseScholar", name: "Wise Scholar", gender: "中", category: "欧美多语种 · 通用声", tag: "乌克兰语"),
        VoiceOption(id: "Dutch_kindhearted_girl", name: "Kind-hearted girl", gender: "女", category: "欧美多语种 · 女声", tag: "荷兰语"),
        VoiceOption(id: "Dutch_bossy_leader", name: "Bossy leader", gender: "中", category: "欧美多语种 · 通用声", tag: "荷兰语"),
        VoiceOption(id: "Vietnamese_kindhearted_girl", name: "Kind-hearted girl", gender: "女", category: "亚洲多语种 · 女声", tag: "越南语"),
        VoiceOption(id: "Thai_male_1_sample8", name: "Serene Man", gender: "男", category: "亚洲多语种 · 男声", tag: "泰语"),
        VoiceOption(id: "Thai_male_2_sample2", name: "Friendly Man", gender: "男", category: "亚洲多语种 · 男声", tag: "泰语"),
        VoiceOption(id: "Thai_female_1_sample1", name: "Confident Woman", gender: "女", category: "亚洲多语种 · 女声", tag: "泰语"),
        VoiceOption(id: "Thai_female_2_sample2", name: "Energetic Woman", gender: "女", category: "亚洲多语种 · 女声", tag: "泰语"),
        VoiceOption(id: "Polish_male_1_sample4", name: "Male Narrator", gender: "男", category: "欧美多语种 · 男声", tag: "波兰语"),
        VoiceOption(id: "Polish_male_2_sample3", name: "Male Anchor", gender: "男", category: "欧美多语种 · 男声", tag: "波兰语"),
        VoiceOption(id: "Polish_female_1_sample1", name: "Calm Woman", gender: "女", category: "欧美多语种 · 女声", tag: "波兰语"),
        VoiceOption(id: "Polish_female_2_sample3", name: "Casual Woman", gender: "女", category: "欧美多语种 · 女声", tag: "波兰语"),
        VoiceOption(id: "Romanian_male_1_sample2", name: "Reliable Man", gender: "男", category: "欧美多语种 · 男声", tag: "罗马尼亚语"),
        VoiceOption(id: "Romanian_male_2_sample1", name: "Energetic Youth", gender: "男", category: "欧美多语种 · 男声", tag: "罗马尼亚语"),
        VoiceOption(id: "Romanian_female_1_sample4", name: "Optimistic Youth", gender: "女", category: "欧美多语种 · 女声", tag: "罗马尼亚语"),
        VoiceOption(id: "Romanian_female_2_sample1", name: "Gentle Woman", gender: "女", category: "欧美多语种 · 女声", tag: "罗马尼亚语"),
        VoiceOption(id: "greek_male_1a_v1", name: "Thoughtful Mentor", gender: "男", category: "欧美多语种 · 男声", tag: "希腊语"),
        VoiceOption(id: "Greek_female_1_sample1", name: "Gentle Lady", gender: "女", category: "欧美多语种 · 女声", tag: "希腊语"),
        VoiceOption(id: "Greek_female_2_sample3", name: "Girl Next Door", gender: "女", category: "欧美多语种 · 女声", tag: "希腊语"),
        VoiceOption(id: "czech_male_1_v1", name: "Assured Presenter", gender: "男", category: "欧美多语种 · 男声", tag: "捷克语"),
        VoiceOption(id: "czech_female_5_v7", name: "Steadfast Narrator", gender: "女", category: "欧美多语种 · 女声", tag: "捷克语"),
        VoiceOption(id: "czech_female_2_v2", name: "Elegant Lady", gender: "女", category: "欧美多语种 · 女声", tag: "捷克语"),
        VoiceOption(id: "finnish_male_3_v1", name: "Upbeat Man", gender: "男", category: "欧美多语种 · 男声", tag: "芬兰语"),
        VoiceOption(id: "finnish_male_1_v2", name: "Friendly Boy", gender: "男", category: "欧美多语种 · 男声", tag: "芬兰语"),
        VoiceOption(id: "finnish_female_4_v1", name: "Assetive Woman", gender: "女", category: "欧美多语种 · 女声", tag: "芬兰语"),
        VoiceOption(id: "hindi_male_1_v2", name: "Trustworthy Advisor", gender: "男", category: "亚洲多语种 · 男声", tag: "印地语"),
        VoiceOption(id: "hindi_female_2_v1", name: "Tranquil Woman", gender: "女", category: "亚洲多语种 · 女声", tag: "印地语"),
        VoiceOption(id: "hindi_female_1_v2", name: "News Anchor", gender: "女", category: "亚洲多语种 · 女声", tag: "印地语"),
    ]

    static let minimaxFeaturedIds: [String] = [
        "female-tianmei",
        "female-shaonv",
        "female-yujie",
        "female-chengshu",
        "Chinese (Mandarin)_News_Anchor",
        "Chinese (Mandarin)_Warm_Bestie",
        "Chinese (Mandarin)_Sweet_Lady",
        "male-qn-jingying",
        "male-qn-qingse",
        "Chinese (Mandarin)_Reliable_Executive",
        "Chinese (Mandarin)_Gentleman",
        "Chinese (Mandarin)_Radio_Host",
    ]

    static var minimaxModels: [(id: String, label: String)] {
        [
            ("speech-2.8-hd", L("speech-2.8-hd (Flagship HD · Recommended)", "speech-2.8-hd（旗舰高表现力 · 推荐）")),
            ("speech-2.8-turbo", L("speech-2.8-turbo (Flagship Turbo · Fast)", "speech-2.8-turbo（旗舰极速低延迟）")),
            ("speech-2.6-hd", L("speech-2.6-hd (HD Natural)", "speech-2.6-hd（高清自然）")),
            ("speech-2.6-turbo", L("speech-2.6-turbo (Turbo Low-Latency)", "speech-2.6-turbo（极速低延迟）")),
            ("speech-02-hd", L("speech-02-hd (Classic HD)", "speech-02-hd（经典高稳 HD）")),
            ("speech-02-turbo", L("speech-02-turbo (Classic Turbo)", "speech-02-turbo（经典 Turbo）")),
        ]
    }

    static func findMiniMaxVoice(id: String) -> VoiceOption? {
        let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
        return minimaxVoices.first { $0.id == trimmed }
    }
}
