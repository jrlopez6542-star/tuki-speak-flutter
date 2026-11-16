// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'user_progress.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

UserProgress _$UserProgressFromJson(Map<String, dynamic> json) => UserProgress(
  v: (json['v'] as num?)?.toInt() ?? 2,
  xp: (json['xp'] as num?)?.toInt() ?? 0,
  coins: (json['coins'] as num?)?.toInt() ?? 50,
  streak: (json['streak'] as num?)?.toInt() ?? 0,
  bestStreak: (json['bestStreak'] as num?)?.toInt() ?? 0,
  freezes: (json['freezes'] as num?)?.toInt() ?? 0,
  hearts: (json['hearts'] as num?)?.toInt() ?? 5,
  heartTs: (json['heartTs'] as num?)?.toInt() ?? 0,
  reviewed: (json['reviewed'] as num?)?.toInt() ?? 0,
  chats: (json['chats'] as num?)?.toInt() ?? 0,
  lives: (json['lives'] as num?)?.toInt() ?? 0,
  spoken: (json['spoken'] as num?)?.toInt() ?? 0,
  sessions: (json['sessions'] as num?)?.toInt() ?? 0,
  lastDay: json['lastDay'] as String?,
  placement: json['placement'],
  placementFree: json['placementFree'] as Map<String, dynamic>?,
  chatProfile: json['chatProfile'] as String?,
  mt: (json['mt'] as num?)?.toInt() ?? 0,
  fix251: (json['fix251'] as num?)?.toInt() ?? 0,
  done: json['done'] as Map<String, dynamic>? ?? const <String, dynamic>{},
  unitsDone:
      json['unitsDone'] as Map<String, dynamic>? ?? const <String, dynamic>{},
  deck: json['deck'] as Map<String, dynamic>? ?? const <String, dynamic>{},
  snd: json['snd'] as Map<String, dynamic>? ?? const <String, dynamic>{},
  ear: json['ear'] as Map<String, dynamic>? ?? const <String, dynamic>{},
  wd: json['wd'] as Map<String, dynamic>? ?? const <String, dynamic>{},
  ph: json['ph'] as Map<String, dynamic>? ?? const <String, dynamic>{},
  days: json['days'] as Map<String, dynamic>? ?? const <String, dynamic>{},
  stories:
      json['stories'] as Map<String, dynamic>? ?? const <String, dynamic>{},
  radio: json['radio'] as Map<String, dynamic>? ?? const <String, dynamic>{},
  badges: json['badges'] as Map<String, dynamic>? ?? const <String, dynamic>{},
  quests: json['quests'] as Map<String, dynamic>? ?? const <String, dynamic>{},
  plans: json['plans'] as Map<String, dynamic>? ?? const <String, dynamic>{},
  challenges:
      json['challenges'] as Map<String, dynamic>? ?? const <String, dynamic>{},
  hard: json['hard'] as Map<String, dynamic>? ?? const <String, dynamic>{},
  chests:
      json['chests'] as Map<String, dynamic>? ??
      const <String, dynamic>{'dailyClaimed': null},
  tukiSkin:
      json['tukiSkin'] as Map<String, dynamic>? ??
      const <String, dynamic>{
        'hat': 'none',
        'outfit': 'none',
        'hand': 'none',
        'plumage': 'classic',
        'owned': <dynamic>[
          'hat:none',
          'outfit:none',
          'hand:none',
          'plumage:classic',
        ],
      },
  settings:
      json['settings'] as Map<String, dynamic>? ?? defaultProgressSettings,
  summaries: json['summaries'] as List<dynamic>? ?? const <dynamic>[],
  interviews: json['interviews'] as List<dynamic>? ?? const <dynamic>[],
  convoItems: json['convoItems'] as List<dynamic>? ?? const <dynamic>[],
  sumPending: json['sumPending'] as List<dynamic>? ?? const <dynamic>[],
  tc:
      json['tc'] as Map<String, dynamic>? ??
      const <String, dynamic>{
        'items': <String, dynamic>{},
        'ai': <dynamic>[],
        'sessions': 0,
        'xp': 0,
        'ok': 0,
        'first': 0,
      },
  pd:
      json['pd'] as Map<String, dynamic>? ??
      const <String, dynamic>{
        'days': <String, dynamic>{},
        'recent': <dynamic>[],
        'best': 0,
      },
);

Map<String, dynamic> _$UserProgressToJson(UserProgress instance) =>
    <String, dynamic>{
      'v': instance.v,
      'xp': instance.xp,
      'coins': instance.coins,
      'streak': instance.streak,
      'bestStreak': instance.bestStreak,
      'freezes': instance.freezes,
      'hearts': instance.hearts,
      'heartTs': instance.heartTs,
      'reviewed': instance.reviewed,
      'chats': instance.chats,
      'lives': instance.lives,
      'spoken': instance.spoken,
      'sessions': instance.sessions,
      'lastDay': instance.lastDay,
      'placement': instance.placement,
      'placementFree': instance.placementFree,
      'chatProfile': instance.chatProfile,
      'mt': instance.mt,
      'fix251': instance.fix251,
      'done': instance.done,
      'unitsDone': instance.unitsDone,
      'deck': instance.deck,
      'snd': instance.snd,
      'ear': instance.ear,
      'wd': instance.wd,
      'ph': instance.ph,
      'days': instance.days,
      'stories': instance.stories,
      'radio': instance.radio,
      'badges': instance.badges,
      'quests': instance.quests,
      'plans': instance.plans,
      'challenges': instance.challenges,
      'hard': instance.hard,
      'chests': instance.chests,
      'tukiSkin': instance.tukiSkin,
      'settings': instance.settings,
      'summaries': instance.summaries,
      'interviews': instance.interviews,
      'convoItems': instance.convoItems,
      'sumPending': instance.sumPending,
      'tc': instance.tc,
      'pd': instance.pd,
    };
