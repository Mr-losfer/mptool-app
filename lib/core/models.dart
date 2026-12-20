/// 数据模型：全部为不可变值对象，解析后端 JSON 时对缺失字段做宽松兜底。

int asInt(dynamic v, [int fallback = 0]) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? double.tryParse(v)?.toInt() ?? fallback;
  return fallback;
}

double asDouble(dynamic v, [double fallback = 0]) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? fallback;
  return fallback;
}

bool asBool(dynamic v) {
  if (v is bool) return v;
  if (v is num) return v != 0;
  return v == 'true' || v == '1';
}

String asStr(dynamic v, [String fallback = '']) {
  if (v == null) return fallback;
  if (v is String) return v;
  return v.toString();
}

Map<String, dynamic> asMap(dynamic v) =>
    v is Map ? v.map((k, val) => MapEntry(k.toString(), val)) : <String, dynamic>{};

List<Map<String, dynamic>> asMapList(dynamic v) =>
    v is List ? v.map((e) => asMap(e)).toList() : <Map<String, dynamic>>[];

class AppUser {
  const AppUser({
    required this.id,
    required this.email,
    required this.nickname,
    required this.isAdmin,
    required this.isSuper,
    required this.isVip,
    required this.vipLevel,
    required this.vipUntil,
    required this.hasPassword,
    required this.losferBound,
    required this.losferNickname,
    required this.losferAvatar,
    required this.apiKey,
    required this.playerKey,
  });

  final int id;
  final String email;
  final String nickname;
  final bool isAdmin;
  final bool isSuper;
  final bool isVip;
  final String vipLevel;
  final String? vipUntil;
  final bool hasPassword;
  final bool losferBound;
  final String losferNickname;
  final String losferAvatar;
  final String apiKey;
  final String playerKey;

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        id: asInt(j['id']),
        email: asStr(j['email']),
        nickname: asStr(j['nickname']),
        isAdmin: asBool(j['is_admin']),
        isSuper: asBool(j['is_super']),
        isVip: asBool(j['is_vip']),
        vipLevel: asStr(j['vip_level']),
        vipUntil: j['vip_until'] == null ? null : asStr(j['vip_until']),
        hasPassword: asBool(j['has_password']),
        losferBound: asBool(j['losfer_bound']),
        losferNickname: asStr(j['losfer_nickname']),
        losferAvatar: asStr(j['losfer_avatar']),
        apiKey: asStr(j['api_key']),
        playerKey: asStr(j['player_key']),
      );

  String get displayName => nickname.isNotEmpty ? nickname : (losferNickname.isNotEmpty ? losferNickname : email);
}

class UsageBucket {
  const UsageBucket({required this.used, required this.limit});
  final int used;
  final int limit;

  factory UsageBucket.fromJson(dynamic v) {
    final m = asMap(v);
    return UsageBucket(used: asInt(m['used']), limit: asInt(m['limit']));
  }
}

class QuotaInfo {
  const QuotaInfo({
    required this.level,
    required this.levelLabel,
    required this.rpm,
    required this.rpd,
    required this.rm,
    required this.maxClouds,
    required this.maxAccounts,
    required this.exempt,
    required this.dayUsed,
    required this.dayLimit,
    required this.monthUsed,
    required this.monthLimit,
    required this.usedClouds,
    required this.usedAccounts,
  });

  final String level;
  final String levelLabel;
  final int rpm;
  final int rpd;
  final int rm;
  final int maxClouds;
  final int maxAccounts;
  final bool exempt;
  final int dayUsed;
  final int dayLimit;
  final int monthUsed;
  final int monthLimit;
  final int usedClouds;
  final int usedAccounts;

  factory QuotaInfo.fromJson(dynamic raw) {
    final j = asMap(raw);
    final usage = asMap(j['usage']);
    final day = UsageBucket.fromJson(usage['day']);
    final month = UsageBucket.fromJson(usage['month']);
    return QuotaInfo(
      level: asStr(j['level'], 'free'),
      levelLabel: asStr(j['level_label'], '免费用户'),
      rpm: asInt(j['rpm']),
      rpd: asInt(j['rpd']),
      rm: asInt(j['rm']),
      maxClouds: asInt(j['max_clouds']),
      maxAccounts: asInt(j['max_accounts']),
      exempt: asBool(j['exempt']),
      dayUsed: day.used,
      dayLimit: day.limit,
      monthUsed: month.used,
      monthLimit: month.limit,
      usedClouds: asInt(j['used_clouds']),
      usedAccounts: asInt(j['used_accounts']),
    );
  }

  static const empty = QuotaInfo(
    level: 'free',
    levelLabel: '免费用户',
    rpm: 0,
    rpd: 0,
    rm: 0,
    maxClouds: 0,
    maxAccounts: 0,
    exempt: false,
    dayUsed: 0,
    dayLimit: 0,
    monthUsed: 0,
    monthLimit: 0,
    usedClouds: 0,
    usedAccounts: 0,
  );
}

class MeData {
  const MeData({required this.user, required this.quota});
  final AppUser user;
  final QuotaInfo quota;

  factory MeData.fromJson(Map<String, dynamic> j) => MeData(
        user: AppUser.fromJson(asMap(j['user'])),
        quota: QuotaInfo.fromJson(j['quota']),
      );
}

class WxAccount {
  const WxAccount({
    required this.id,
    required this.nickname,
    required this.alias,
    required this.userName,
    required this.headImg,
    required this.biz,
    required this.status,
    required this.videoCount,
    required this.audioCount,
    required this.imageCount,
    required this.refreshAt,
    required this.createdAt,
    required this.realtimeNotify,
    required this.today,
    required this.week,
    required this.month,
    required this.year,
  });

  final int id;
  final String nickname;
  final String alias;
  final String userName;
  final String headImg;
  final String biz;
  final String status;
  final int videoCount;
  final int audioCount;
  final int imageCount;
  final String refreshAt;
  final String createdAt;
  final bool realtimeNotify;
  final int today;
  final int week;
  final int month;
  final int year;

  bool get isActive => status == 'active';
  String get displayName => nickname.isNotEmpty ? nickname : (alias.isNotEmpty ? alias : userName);
  String get handle => alias.isNotEmpty ? alias : userName;

  factory WxAccount.fromJson(Map<String, dynamic> j) {
    final r = asMap(j['resolve']);
    return WxAccount(
      id: asInt(j['id']),
      nickname: asStr(j['nickname']),
      alias: asStr(j['alias']),
      userName: asStr(j['user_name']),
      headImg: asStr(j['head_img']),
      biz: asStr(j['biz']),
      status: asStr(j['status'], 'active'),
      videoCount: asInt(j['video_count']),
      audioCount: asInt(j['audio_count']),
      imageCount: asInt(j['image_count']),
      refreshAt: asStr(j['cookie_updated_at']),
      createdAt: asStr(j['created_at']),
      realtimeNotify: asBool(j['realtime_notify']),
      today: asInt(r['today']),
      week: asInt(r['week']),
      month: asInt(r['month']),
      year: asInt(r['year']),
    );
  }
}

class WxAccountsData {
  const WxAccountsData({required this.accounts, required this.videos, required this.today, required this.week, required this.month, required this.year});
  final List<WxAccount> accounts;
  final int videos;
  final int today;
  final int week;
  final int month;
  final int year;

  factory WxAccountsData.fromJson(Map<String, dynamic> j) {
    final t = asMap(j['totals']);
    return WxAccountsData(
      accounts: asMapList(j['accounts']).map(WxAccount.fromJson).toList(),
      videos: asInt(t['videos']),
      today: asInt(t['today']),
      week: asInt(t['week']),
      month: asInt(t['month']),
      year: asInt(t['year']),
    );
  }
}

class PluginField {
  const PluginField({
    required this.key,
    required this.label,
    required this.type,
    required this.placeholder,
    required this.required,
    required this.defaultValue,
    required this.showIf,
    required this.options,
    required this.warnOffZh,
    required this.warnOffUg,
  });

  final String key;
  final String label;
  final String type; // text / password / textarea / select / switch
  final String placeholder;
  final bool required;
  final String defaultValue;
  final Map<String, String> showIf;
  final List<MapEntry<String, String>> options;
  final String warnOffZh;
  final String warnOffUg;

  factory PluginField.fromJson(Map<String, dynamic> j) {
    final options = <MapEntry<String, String>>[];
    if (j['options'] is List) {
      for (final o in (j['options'] as List)) {
        final m = asMap(o);
        options.add(MapEntry(asStr(m['value']), asStr(m['label'], asStr(m['value']))));
      }
    }
    final showIf = <String, String>{};
    if (j['show_if'] is Map) {
      asMap(j['show_if']).forEach((k, v) => showIf[k] = asStr(v));
    }
    final warn = asMap(j['warn_off']);
    return PluginField(
      key: asStr(j['key']),
      label: asStr(j['label'], asStr(j['key'])),
      type: asStr(j['type'], 'text'),
      placeholder: asStr(j['placeholder']),
      required: j['required'] != false,
      defaultValue: j['default'] == null ? '' : asStr(j['default']),
      showIf: showIf,
      options: options,
      warnOffZh: asStr(warn['zh']),
      warnOffUg: asStr(warn['ug']),
    );
  }
}

class CloudPlugin {
  const CloudPlugin({
    required this.code,
    required this.name,
    required this.desc,
    required this.icon,
    required this.fields,
    required this.addHint,
    required this.loginModes,
    required this.qrSupported,
    required this.rootId,
    required this.rootName,
    required this.hidden,
  });

  final String code;
  final String name;
  final String desc;
  final String icon;
  final List<PluginField> fields;
  final String addHint;
  final List<MapEntry<String, String>> loginModes;
  final bool qrSupported;
  final String rootId;
  final String rootName;
  final bool hidden;

  bool get supportsPassword => loginModes.isEmpty || loginModes.any((m) => m.key == 'password' || m.key == 'cookie');

  factory CloudPlugin.fromJson(Map<String, dynamic> j) {
    final modes = <MapEntry<String, String>>[];
    if (j['login_modes'] is List) {
      for (final m in (j['login_modes'] as List)) {
        final mm = asMap(m);
        modes.add(MapEntry(asStr(mm['key']), asStr(mm['label'], asStr(mm['key']))));
      }
    }
    return CloudPlugin(
      code: asStr(j['code']),
      name: asStr(j['name'], asStr(j['code'])),
      desc: asStr(j['desc']),
      icon: asStr(j['icon']),
      fields: asMapList(j['fields']).map(PluginField.fromJson).toList(),
      addHint: asStr(j['add_hint']),
      loginModes: modes,
      qrSupported: asBool(j['qr_supported']),
      rootId: asStr(j['root_id'], '-11'),
      rootName: asStr(j['root_name'], '全部文件'),
      hidden: asBool(j['hidden']),
    );
  }
}

class CloudAccount {
  const CloudAccount({
    required this.id,
    required this.plugin,
    required this.pluginName,
    required this.rootId,
    required this.rootName,
    required this.username,
    required this.owner,
    required this.nickname,
    required this.avatar,
    required this.status,
    required this.statusMsg,
    required this.capacity,
    required this.available,
    required this.used,
    required this.fileCount,
    required this.lastCheckAt,
    required this.lastOkAt,
    required this.createdAt,
    required this.resolveToday,
    required this.resolveMonth,
    required this.resolveYear,
    required this.failTotal,
    required this.loginFailTotal,
  });

  final int id;
  final String plugin;
  final String pluginName;
  final String rootId;
  final String rootName;
  final String username;
  final String owner;
  final String nickname;
  final String avatar;
  final String status;
  final String statusMsg;
  final int capacity;
  final int available;
  final int used;
  final int fileCount;
  final String lastCheckAt;
  final String lastOkAt;
  final String createdAt;
  final int resolveToday;
  final int resolveMonth;
  final int resolveYear;
  final int failTotal;
  final int loginFailTotal;

  bool get isActive => status == 'active';
  String get displayName => nickname.isNotEmpty ? nickname : username;

  factory CloudAccount.fromJson(Map<String, dynamic> j) => CloudAccount(
        id: asInt(j['id']),
        plugin: asStr(j['plugin']),
        pluginName: asStr(j['plugin_name'], asStr(j['plugin'])),
        rootId: asStr(j['root_id'], '-11'),
        rootName: asStr(j['root_name'], '全部文件'),
        username: asStr(j['username']),
        owner: asStr(j['owner']),
        nickname: asStr(j['nickname']),
        avatar: asStr(j['avatar']),
        status: asStr(j['status'], 'active'),
        statusMsg: asStr(j['status_msg']),
        capacity: asInt(j['capacity']),
        available: asInt(j['available']),
        used: asInt(j['used']),
        fileCount: asInt(j['file_count']),
        lastCheckAt: asStr(j['last_check_at']),
        lastOkAt: asStr(j['last_ok_at']),
        createdAt: asStr(j['created_at']),
        resolveToday: asInt(j['resolve_today']),
        resolveMonth: asInt(j['resolve_month']),
        resolveYear: asInt(j['resolve_year']),
        failTotal: asInt(j['fail_total']),
        loginFailTotal: asInt(j['login_fail_total']),
      );
}

class CloudQuota {
  const CloudQuota({required this.level, required this.levelName, required this.limit, required this.ownCount, required this.overLimit, required this.atLimit, required this.exempt});
  final String level;
  final String levelName;
  final int limit;
  final int ownCount;
  final int overLimit;
  final bool atLimit;
  final bool exempt;

  factory CloudQuota.fromJson(dynamic raw) {
    final j = asMap(raw);
    return CloudQuota(
      level: asStr(j['level'], 'free'),
      levelName: asStr(j['level_name'], '免费用户'),
      limit: asInt(j['limit']),
      ownCount: asInt(j['own_count']),
      overLimit: asInt(j['over_limit']),
      atLimit: asBool(j['at_limit']),
      exempt: asBool(j['exempt']),
    );
  }
}

class CloudsData {
  const CloudsData({
    required this.accounts,
    required this.plugins,
    required this.quota,
    required this.addEnabled,
    required this.drives,
    required this.files,
    required this.expired,
    required this.resolveToday,
  });

  final List<CloudAccount> accounts;
  final List<CloudPlugin> plugins;
  final CloudQuota quota;
  final bool addEnabled;
  final int drives;
  final int files;
  final int expired;
  final int resolveToday;

  factory CloudsData.fromJson(Map<String, dynamic> j) {
    final t = asMap(j['totals']);
    final plugins = asMapList(j['plugins']).map(CloudPlugin.fromJson).toList();
    return CloudsData(
      accounts: asMapList(j['accounts']).map(CloudAccount.fromJson).toList(),
      plugins: plugins.isEmpty ? _fallbackPlugins : plugins,
      quota: CloudQuota.fromJson(j['quota']),
      addEnabled: j['cloud_add_enabled'] != false && j['cloud_add_enabled'] != '0',
      drives: asInt(t['drives']),
      files: asInt(t['files']),
      expired: asInt(t['expired']),
      resolveToday: asInt(t['resolve_today']),
    );
  }
}

const List<CloudPlugin> _fallbackPlugins = [
  CloudPlugin(
    code: 'cloud189',
    name: '天翼云盘',
    desc: '',
    icon: '',
    fields: [
      PluginField(key: 'username', label: '账号', type: 'text', placeholder: '', required: true, defaultValue: '', showIf: {}, options: [], warnOffZh: '', warnOffUg: ''),
      PluginField(key: 'password', label: '密码', type: 'password', placeholder: '', required: true, defaultValue: '', showIf: {}, options: [], warnOffZh: '', warnOffUg: ''),
    ],
    addHint: '',
    loginModes: [MapEntry('password', '账号密码')],
    qrSupported: false,
    rootId: '-11',
    rootName: '全部文件',
    hidden: false,
  ),
];

class CloudFile {
  const CloudFile({
    required this.id,
    required this.name,
    required this.isFolder,
    required this.size,
    required this.updated,
    required this.extra,
    required this.path,
    required this.accountId,
    required this.kind,
  });

  final String id;
  final String name;
  final bool isFolder;
  final int size;
  final String updated;
  final Map<String, dynamic> extra;
  final String path;
  final int accountId;
  final String kind;

  factory CloudFile.fromJson(Map<String, dynamic> j, {required bool folder, int accountId = 0, String path = ''}) => CloudFile(
        id: asStr(j['id']),
        name: asStr(j['name'], asStr(j['id'])),
        isFolder: folder,
        size: asInt(j['size']),
        updated: asStr(j['updated'] ?? j['updated_at'] ?? j['time']),
        extra: asMap(j['extra']),
        path: path,
        accountId: accountId,
        kind: asStr(j['kind']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'size': size,
        'updated': updated,
        'extra': extra,
        'kind': kind,
      };
}

class CloudListResult {
  const CloudListResult({required this.folders, required this.files, required this.total, required this.totalPages, required this.page, required this.size});
  final List<CloudFile> folders;
  final List<CloudFile> files;
  final int total;
  final int totalPages;
  final int page;
  final int size;
}

class ShareItem {
  const ShareItem({
    required this.code,
    required this.kind,
    required this.accountId,
    required this.accountName,
    required this.fileId,
    required this.name,
    required this.size,
    required this.ftype,
    required this.visits,
    required this.downloads,
    required this.lastVisitIp,
    required this.lastDownloadIp,
    required this.lastVisitAt,
    required this.createdAt,
    required this.revoked,
    required this.url,
  });

  final String code;
  final String kind;
  final int accountId;
  final String accountName;
  final String fileId;
  final String name;
  final int size;
  final String ftype;
  final int visits;
  final int downloads;
  final String lastVisitIp;
  final String lastDownloadIp;
  final String lastVisitAt;
  final String createdAt;
  final bool revoked;
  final String url;

  factory ShareItem.fromJson(Map<String, dynamic> j) => ShareItem(
        code: asStr(j['code']),
        kind: asStr(j['kind']),
        accountId: asInt(j['account_id']),
        accountName: asStr(j['account_name']),
        fileId: asStr(j['file_id']),
        name: asStr(j['name'], '未命名文件'),
        size: asInt(j['size']),
        ftype: asStr(j['ftype'], 'file'),
        visits: asInt(j['visits']),
        downloads: asInt(j['downloads']),
        lastVisitIp: asStr(j['last_visit_ip']),
        lastDownloadIp: asStr(j['last_download_ip']),
        lastVisitAt: asStr(j['last_visit_at']),
        createdAt: asStr(j['created_at']),
        revoked: asBool(j['revoked']),
        url: asStr(j['url']),
      );
}

class SharesData {
  const SharesData({required this.shares, required this.active, required this.visits, required this.downloads});
  final List<ShareItem> shares;
  final int active;
  final int visits;
  final int downloads;

  factory SharesData.fromJson(Map<String, dynamic> j) {
    final t = asMap(j['total']);
    return SharesData(
      shares: asMapList(j['shares']).map(ShareItem.fromJson).toList(),
      active: asInt(t['active']),
      visits: asInt(t['visits']),
      downloads: asInt(t['downloads']),
    );
  }
}

class Plan {
  const Plan({
    required this.id,
    required this.name,
    required this.level,
    required this.days,
    required this.price,
    required this.originalPrice,
    required this.description,
    required this.rpm,
    required this.rpd,
    required this.rm,
    required this.maxClouds,
    required this.maxAccounts,
  });

  final int id;
  final String name;
  final String level;
  final int days;
  final String price;
  final String originalPrice;
  final String description;
  final int rpm;
  final int rpd;
  final int rm;
  final int maxClouds;
  final int maxAccounts;

  factory Plan.fromJson(Map<String, dynamic> j) => Plan(
        id: asInt(j['id']),
        name: asStr(j['name']),
        level: asStr(j['level'], 'free'),
        days: asInt(j['days']),
        price: asStr(j['price'], '0'),
        originalPrice: asStr(j['original_price']),
        description: asStr(j['description']),
        rpm: asInt(j['rpm']),
        rpd: asInt(j['rpd']),
        rm: asInt(j['rm']),
        maxClouds: asInt(j['max_clouds']),
        maxAccounts: asInt(j['max_accounts']),
      );
}

class PlansData {
  const PlansData({required this.plans, required this.free});
  final List<Plan> plans;
  final Plan? free;

  factory PlansData.fromJson(Map<String, dynamic> j) => PlansData(
        plans: asMapList(j['plans']).map(Plan.fromJson).toList(),
        free: j['free'] == null ? null : Plan.fromJson(asMap(j['free'])),
      );
}

class ExportTask {
  const ExportTask({
    required this.id,
    required this.status,
    required this.kind,
    required this.done,
    required this.total,
    required this.resultName,
    required this.error,
    required this.createdAt,
  });

  final int id;
  final String status;
  final String kind;
  final int done;
  final int total;
  final String resultName;
  final String error;
  final String createdAt;

  factory ExportTask.fromJson(Map<String, dynamic> j) => ExportTask(
        id: asInt(j['id']),
        status: asStr(j['status'], 'pending'),
        kind: asStr(j['kind'], 'wx'),
        done: asInt(j['done']),
        total: asInt(j['total']),
        resultName: asStr(j['result_name']),
        error: asStr(j['error']),
        createdAt: asStr(j['created_at']),
      );
}

class UpdateAsset {
  const UpdateAsset({required this.name, required this.url, required this.size});
  final String name;
  final String url;
  final int size;

  bool get isApk => name.toLowerCase().endsWith('.apk');
  bool get isIpa => name.toLowerCase().endsWith('.ipa');
}

class UpdateInfo {
  const UpdateInfo({
    required this.tag,
    required this.version,
    required this.notes,
    required this.publishedAt,
    required this.assets,
  });

  final String tag;
  final String version;
  final String notes;
  final String publishedAt;
  final List<UpdateAsset> assets;

  UpdateAsset? get apk {
    for (final a in assets) {
      if (a.isApk) return a;
    }
    return null;
  }

  UpdateAsset? get ipa {
    for (final a in assets) {
      if (a.isIpa) return a;
    }
    return null;
  }
}
