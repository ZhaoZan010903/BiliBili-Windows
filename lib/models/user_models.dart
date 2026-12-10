class BiliUser {
  final int mid;
  final String uname;
  final String face;
  final String sign;
  final int level;
  final int currentExp;
  final int nextExp;
  final double money;
  final bool isVip;
  final String vipLabel;
  final int following;
  final int follower;
  final int dynamicCount;

  const BiliUser({
    required this.mid,
    required this.uname,
    required this.face,
    this.sign = '',
    this.level = 0,
    this.currentExp = 0,
    this.nextExp = 0,
    this.money = 0,
    this.isVip = false,
    this.vipLabel = '',
    this.following = 0,
    this.follower = 0,
    this.dynamicCount = 0,
  });

  BiliUser copyWith({
    int? following,
    int? follower,
    int? dynamicCount,
    String? sign,
  }) {
    return BiliUser(
      mid: mid,
      uname: uname,
      face: face,
      sign: sign ?? this.sign,
      level: level,
      currentExp: currentExp,
      nextExp: nextExp,
      money: money,
      isVip: isVip,
      vipLabel: vipLabel,
      following: following ?? this.following,
      follower: follower ?? this.follower,
      dynamicCount: dynamicCount ?? this.dynamicCount,
    );
  }

  factory BiliUser.fromNavJson(Map<String, dynamic> data) {
    final levelInfo = data['level_info'] is Map
        ? Map<String, dynamic>.from(data['level_info'])
        : const <String, dynamic>{};
    final vipLabelMap = data['vip_label'] is Map
        ? Map<String, dynamic>.from(data['vip_label'])
        : const <String, dynamic>{};
    final rawNext = levelInfo['next_exp'];
    final nextExp = rawNext is num ? rawNext.toInt() : 0;

    return BiliUser(
      mid: (data['mid'] as num?)?.toInt() ?? 0,
      uname: data['uname']?.toString() ?? '',
      face: data['face']?.toString() ?? '',
      level: (levelInfo['current_level'] as num?)?.toInt() ?? 0,
      currentExp: (levelInfo['current_exp'] as num?)?.toInt() ?? 0,
      nextExp: nextExp,
      money: (data['money'] as num?)?.toDouble() ?? 0,
      isVip: ((data['vipStatus'] as num?)?.toInt() ?? 0) == 1,
      vipLabel: vipLabelMap['text']?.toString() ?? '',
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BiliUser &&
        other.mid == mid &&
        other.uname == uname &&
        other.face == face &&
        other.sign == sign &&
        other.level == level &&
        other.currentExp == currentExp &&
        other.nextExp == nextExp &&
        other.money == money &&
        other.isVip == isVip &&
        other.vipLabel == vipLabel &&
        other.following == following &&
        other.follower == follower &&
        other.dynamicCount == dynamicCount;
  }

  @override
  int get hashCode => Object.hash(
        mid,
        uname,
        face,
        sign,
        level,
        currentExp,
        nextExp,
        money,
        isVip,
        vipLabel,
        following,
        follower,
        dynamicCount,
      );
}

class QrLoginData {
  final String url;
  final String qrcodeKey;

  const QrLoginData({required this.url, required this.qrcodeKey});
}

enum QrPollStatus { waiting, scanned, expired, success, error }

class QrPollResult {
  final QrPollStatus status;
  final String message;

  const QrPollResult({required this.status, required this.message});
}

class FavFolder {
  final int id;
  final int fid;
  final String title;
  final int mediaCount;
  final String cover;
  final bool favState;

  const FavFolder({
    required this.id,
    required this.fid,
    required this.title,
    required this.mediaCount,
    this.cover = '',
    this.favState = false,
  });

  factory FavFolder.fromJson(Map<String, dynamic> json) {
    return FavFolder(
      id: (json['id'] as num?)?.toInt() ?? 0,
      fid: (json['fid'] as num?)?.toInt() ?? 0,
      title: json['title']?.toString() ?? '默认收藏夹',
      mediaCount: (json['media_count'] as num?)?.toInt() ?? 0,
      cover: json['cover']?.toString() ?? '',
      favState: ((json['fav_state'] as num?)?.toInt() ?? 0) == 1,
    );
  }
}

class UpSpaceInfo {
  final int mid;
  final String name;
  final String face;
  final String sign;
  final int level;
  final String topPhoto;
  final bool isFollowed;
  final int following;
  final int follower;
  final bool isVip;
  final String vipLabel;

  const UpSpaceInfo({
    required this.mid,
    required this.name,
    required this.face,
    this.sign = '',
    this.level = 0,
    this.topPhoto = '',
    this.isFollowed = false,
    this.following = 0,
    this.follower = 0,
    this.isVip = false,
    this.vipLabel = '',
  });
}

class BiliRelationUser {
  final int mid;
  final String uname;
  final String face;
  final String sign;
  final int fans;
  final int videos;
  final bool isFollowed;

  const BiliRelationUser({
    required this.mid,
    required this.uname,
    required this.face,
    this.sign = '',
    this.fans = 0,
    this.videos = 0,
    this.isFollowed = false,
  });
}
