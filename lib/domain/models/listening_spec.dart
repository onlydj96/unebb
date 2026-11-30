import 'package:freezed_annotation/freezed_annotation.dart';

import 'package:unebb/domain/models/listening_enums.dart';

part 'listening_spec.freezed.dart';
part 'listening_spec.g.dart';

/// What the next sentence must look like, decided by the app
/// (`ListeningLevelService.specFor`) and sent to `generate-listening-item`.
@freezed
abstract class ListeningSpec with _$ListeningSpec {
  const factory ListeningSpec({
    required CefrBand band,
    required int sentenceCount,
    required LengthUnit lengthUnit,
    required int minLength,
    required int maxLength,
    required ListeningPace pace,
  }) = _ListeningSpec;

  factory ListeningSpec.fromJson(Map<String, dynamic> json) =>
      _$ListeningSpecFromJson(json);
}
