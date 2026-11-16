// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'lesson.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

QuizQuestion _$QuizQuestionFromJson(Map<String, dynamic> json) => QuizQuestion(
  q: json['q'] as String,
  say: json['say'] as String,
  opts: (json['opts'] as List<dynamic>).map((e) => e as String).toList(),
  a: (json['a'] as num).toInt(),
);

Map<String, dynamic> _$QuizQuestionToJson(QuizQuestion instance) =>
    <String, dynamic>{
      'q': instance.q,
      'say': instance.say,
      'opts': instance.opts,
      'a': instance.a,
    };

Lesson _$LessonFromJson(Map<String, dynamic> json) => Lesson(
  id: json['id'] as String,
  unitId: json['unitId'] as String,
  idx: (json['idx'] as num).toInt(),
  li: (json['li'] as num).toInt(),
  type: json['type'] as String?,
  sound: json['sound'] as String,
  title: json['title'] as String,
  icon: json['icon'] as String,
  expl: json['expl'] as String?,
  mouth: json['mouth'] as String?,
  pairLabels: (json['pairLabels'] as List<dynamic>?)
      ?.map((e) => e as String)
      .toList(),
  ex: (json['ex'] as List<dynamic>?)
      ?.map((e) => (e as List<dynamic>).map((e) => e as String).toList())
      .toList(),
  pairs: (json['pairs'] as List<dynamic>?)
      ?.map((e) => (e as List<dynamic>).map((e) => e as String).toList())
      .toList(),
  quiz: (json['quiz'] as List<dynamic>?)
      ?.map((e) => QuizQuestion.fromJson(e as Map<String, dynamic>))
      .toList(),
  sents: (json['sents'] as List<dynamic>?)
      ?.map((e) => (e as List<dynamic>).map((e) => e as String).toList())
      .toList(),
  scene: json['scene'] as String?,
  lines: (json['lines'] as List<dynamic>?)
      ?.map((e) => (e as List<dynamic>).map((e) => e as String).toList())
      .toList(),
  items: (json['items'] as List<dynamic>?)
      ?.map((e) => (e as List<dynamic>).map((e) => e as String).toList())
      .toList(),
);

Map<String, dynamic> _$LessonToJson(Lesson instance) => <String, dynamic>{
  'id': instance.id,
  'unitId': instance.unitId,
  'idx': instance.idx,
  'li': instance.li,
  'type': instance.type,
  'sound': instance.sound,
  'title': instance.title,
  'icon': instance.icon,
  'expl': instance.expl,
  'mouth': instance.mouth,
  'pairLabels': instance.pairLabels,
  'ex': instance.ex,
  'pairs': instance.pairs,
  'quiz': instance.quiz?.map((e) => e.toJson()).toList(),
  'sents': instance.sents,
  'scene': instance.scene,
  'lines': instance.lines,
  'items': instance.items,
};
