// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'unit.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Guide _$GuideFromJson(Map<String, dynamic> json) => Guide(
  t: json['t'] as String,
  b: json['b'] as String,
  ex: (json['ex'] as List<dynamic>)
      .map((e) => (e as List<dynamic>).map((e) => e as String).toList())
      .toList(),
);

Map<String, dynamic> _$GuideToJson(Guide instance) => <String, dynamic>{
  't': instance.t,
  'b': instance.b,
  'ex': instance.ex,
};

Unit _$UnitFromJson(Map<String, dynamic> json) => Unit(
  id: json['id'] as String,
  title: json['title'] as String,
  icon: json['icon'] as String,
  color: json['color'] as String,
  desc: json['desc'] as String,
  guide: Guide.fromJson(json['guide'] as Map<String, dynamic>),
  lessons: (json['lessons'] as List<dynamic>)
      .map((e) => Lesson.fromJson(e as Map<String, dynamic>))
      .toList(),
);

Map<String, dynamic> _$UnitToJson(Unit instance) => <String, dynamic>{
  'id': instance.id,
  'title': instance.title,
  'icon': instance.icon,
  'color': instance.color,
  'desc': instance.desc,
  'guide': instance.guide.toJson(),
  'lessons': instance.lessons.map((e) => e.toJson()).toList(),
};
