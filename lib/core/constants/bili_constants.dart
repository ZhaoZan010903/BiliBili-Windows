class BiliConstants {
  BiliConstants._();

  static const String userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

  static const String referer = 'https://www.bilibili.com/';
  static const String origin = 'https://www.bilibili.com';

  static const String apiBase = 'https://api.bilibili.com';
  static const String passportBase = 'https://passport.bilibili.com';
  static const String liveApiBase = 'https://api.live.bilibili.com';
  static const String searchApiBase = 'https://s.search.bilibili.com';
  static const String commentBase = 'https://comment.bilibili.com';

  static const Map<String, String> mediaHeaders = {
    'Referer': referer,
    'User-Agent': userAgent,
  };

  static const Map<int, String> qualityLabels = {
    127: '8K 超高清',
    126: '杜比视界',
    125: 'HDR 真彩',
    120: '4K 超清',
    116: '1080P 60帧',
    112: '1080P 高码率',
    80: '1080P 高清',
    64: '720P 高清',
    32: '480P 清晰',
    16: '360P 流畅',
  };

  static const List<BiliPartition> partitions = [
    BiliPartition(rid: 0, name: '全站', iconName: 'all'),
    BiliPartition(rid: 1, name: '动画', iconName: 'animation'),
    BiliPartition(rid: 3, name: '音乐', iconName: 'music'),
    BiliPartition(rid: 129, name: '舞蹈', iconName: 'dance'),
    BiliPartition(rid: 4, name: '游戏', iconName: 'game'),
    BiliPartition(rid: 36, name: '知识', iconName: 'knowledge'),
    BiliPartition(rid: 188, name: '科技', iconName: 'tech'),
    BiliPartition(rid: 234, name: '运动', iconName: 'sports'),
    BiliPartition(rid: 223, name: '汽车', iconName: 'car'),
    BiliPartition(rid: 160, name: '生活', iconName: 'life'),
    BiliPartition(rid: 211, name: '美食', iconName: 'food'),
    BiliPartition(rid: 217, name: '动物圈', iconName: 'animal'),
    BiliPartition(rid: 119, name: '鬼畜', iconName: 'kichiku'),
    BiliPartition(rid: 155, name: '时尚', iconName: 'fashion'),
    BiliPartition(rid: 5, name: '娱乐', iconName: 'entertainment'),
    BiliPartition(rid: 181, name: '影视', iconName: 'cinephile'),
  ];

  static const List<BiliLiveArea> liveAreas = [
    BiliLiveArea(parentId: 0, name: '全部热门'),
    BiliLiveArea(parentId: 2, name: '网游'),
    BiliLiveArea(parentId: 3, name: '手游'),
    BiliLiveArea(parentId: 6, name: '单机游戏'),
    BiliLiveArea(parentId: 9, name: '虚拟主播'),
    BiliLiveArea(parentId: 1, name: '娱乐'),
    BiliLiveArea(parentId: 5, name: '电台'),
    BiliLiveArea(parentId: 10, name: '生活'),
    BiliLiveArea(parentId: 11, name: '知识'),
    BiliLiveArea(parentId: 13, name: '赛事'),
  ];

  static const List<BiliPgcType> pgcTypes = [
    BiliPgcType(seasonType: 1, name: '番剧'),
    BiliPgcType(seasonType: 4, name: '国创'),
    BiliPgcType(seasonType: 2, name: '电影'),
    BiliPgcType(seasonType: 3, name: '纪录片'),
    BiliPgcType(seasonType: 5, name: '电视剧'),
    BiliPgcType(seasonType: 7, name: '综艺'),
  ];
}

class BiliPartition {
  final int rid;
  final String name;
  final String iconName;

  const BiliPartition({
    required this.rid,
    required this.name,
    required this.iconName,
  });
}

class BiliLiveArea {
  final int parentId;
  final String name;

  const BiliLiveArea({required this.parentId, required this.name});
}

class BiliPgcType {
  final int seasonType;
  final String name;

  const BiliPgcType({required this.seasonType, required this.name});
}
