// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'content_models.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

ComprehensionQuestion _$ComprehensionQuestionFromJson(
  Map<String, dynamic> json,
) => ComprehensionQuestion(
  q: json['q'] as String,
  qes: json['qes'] as String,
  opts: (json['opts'] as List<dynamic>).map((e) => e as String).toList(),
  a: (json['a'] as num).toInt(),
);

Map<String, dynamic> _$ComprehensionQuestionToJson(
  ComprehensionQuestion instance,
) => <String, dynamic>{
  'q': instance.q,
  'qes': instance.qes,
  'opts': instance.opts,
  'a': instance.a,
};

Story _$StoryFromJson(Map<String, dynamic> json) => Story(
  id: json['id'] as String,
  level: json['level'] as String,
  title: json['title'] as String,
  icon: json['icon'] as String,
  desc: json['desc'] as String,
  lines: (json['lines'] as List<dynamic>)
      .map((e) => (e as List<dynamic>).map((e) => e as String).toList())
      .toList(),
  qs: (json['qs'] as List<dynamic>)
      .map((e) => ComprehensionQuestion.fromJson(e as Map<String, dynamic>))
      .toList(),
);

Map<String, dynamic> _$StoryToJson(Story instance) => <String, dynamic>{
  'id': instance.id,
  'level': instance.level,
  'title': instance.title,
  'icon': instance.icon,
  'desc': instance.desc,
  'lines': instance.lines,
  'qs': instance.qs.map((e) => e.toJson()).toList(),
};

RadioEpisode _$RadioEpisodeFromJson(Map<String, dynamic> json) => RadioEpisode(
  id: json['id'] as String,
  title: json['title'] as String,
  icon: json['icon'] as String,
  mins: (json['mins'] as num).toInt(),
  desc: json['desc'] as String,
  lines: (json['lines'] as List<dynamic>)
      .map((e) => (e as List<dynamic>).map((e) => e as String).toList())
      .toList(),
  qs: (json['qs'] as List<dynamic>)
      .map((e) => ComprehensionQuestion.fromJson(e as Map<String, dynamic>))
      .toList(),
);

Map<String, dynamic> _$RadioEpisodeToJson(RadioEpisode instance) =>
    <String, dynamic>{
      'id': instance.id,
      'title': instance.title,
      'icon': instance.icon,
      'mins': instance.mins,
      'desc': instance.desc,
      'lines': instance.lines,
      'qs': instance.qs.map((e) => e.toJson()).toList(),
    };

Idiom _$IdiomFromJson(Map<String, dynamic> json) => Idiom(
  index: (json['index'] as num).toInt(),
  en: json['en'] as String,
  es: json['es'] as String,
  exEn: json['exEn'] as String,
  exEs: json['exEs'] as String,
  reg: json['reg'] as String,
);

Map<String, dynamic> _$IdiomToJson(Idiom instance) => <String, dynamic>{
  'index': instance.index,
  'en': instance.en,
  'es': instance.es,
  'exEn': instance.exEn,
  'exEs': instance.exEs,
  'reg': instance.reg,
};

MouthDiagram _$MouthDiagramFromJson(Map<String, dynamic> json) => MouthDiagram(
  t: json['t'] as String,
  lips: json['lips'] as String,
  o: (json['o'] as num).toDouble(),
  v: (json['v'] as num).toInt(),
  cap: json['cap'] as String,
  air: (json['air'] as num?)?.toInt(),
);

Map<String, dynamic> _$MouthDiagramToJson(MouthDiagram instance) =>
    <String, dynamic>{
      't': instance.t,
      'lips': instance.lips,
      'o': instance.o,
      'v': instance.v,
      'cap': instance.cap,
      'air': instance.air,
    };

MouthConfig _$MouthConfigFromJson(Map<String, dynamic> json) => MouthConfig(
  t: json['t'] as String,
  lips: json['lips'] as String,
  o: (json['o'] as num).toDouble(),
  v: (json['v'] as num).toInt(),
  air: (json['air'] as num?)?.toInt(),
);

Map<String, dynamic> _$MouthConfigToJson(MouthConfig instance) =>
    <String, dynamic>{
      't': instance.t,
      'lips': instance.lips,
      'o': instance.o,
      'v': instance.v,
      'air': instance.air,
    };

MouthGuide _$MouthGuideFromJson(Map<String, dynamic> json) => MouthGuide(
  title: json['title'] as String,
  expl: json['expl'] as String,
  words: (json['words'] as List<dynamic>).map((e) => e as String).toList(),
  config: MouthConfig.fromJson(json['config'] as Map<String, dynamic>),
);

Map<String, dynamic> _$MouthGuideToJson(MouthGuide instance) =>
    <String, dynamic>{
      'title': instance.title,
      'expl': instance.expl,
      'words': instance.words,
      'config': instance.config.toJson(),
    };
