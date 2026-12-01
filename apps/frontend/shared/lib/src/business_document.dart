import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

/// Local OCR supplies suggestions, never business verification or consent.
class BusinessDocumentFields {
  BusinessDocumentFields(this.values);
  final Map<String, String> values;
  static final _companyPhonePattern = RegExp(r'^[0-9]{9,20}$');
  static final _formattedCompanyPhonePattern = RegExp(
    r'^(?:\(\s*[0-9]{2,4}\s*\)|[0-9]{2,4})'
    r'[\s.\-‐‑–]*[0-9]{3,4}[\s.\-‐‑–]*[0-9]{4}$',
  );
  static final _companyPhoneExtensionPattern = RegExp(
    r'\s*(?:\(\s*(?:내선\s*[:：]?\s*)?[0-9]{1,6}\s*\)|내선\s*[:：]?\s*[0-9]+)$',
  );

  static bool validCompanyPhone(String value) =>
      _companyPhonePattern.hasMatch(value);

  static String? _parseCompanyPhone(String value) {
    final phone = value.replaceFirst(_companyPhoneExtensionPattern, '').trim();
    if (validCompanyPhone(phone)) return phone;
    if (!_formattedCompanyPhonePattern.hasMatch(phone)) return null;
    return phone.replaceAll(RegExp(r'[^0-9]'), '');
  }

  static const labels = {
    'businessNumber': '사업자등록번호',
    'openedOn': '개업일자 (YYYYMMDD)',
    'company': '사업체명',
    'owner': '대표자명',
    'companyPhone': '회사 대표번호',
    'companyAddress': '사업장 주소',
    'companyAddressDetail': '상세주소 (층·호수 등)',
    'businessType': '업태',
    'businessItem': '종목',
  };

  static BusinessDocumentFields parse(String text) {
    final result = <String, String>{};
    final labels = RegExp(
      r'(사\s*업\s*자\s*등\s*록\s*번\s*호|등\s*록\s*번\s*호|법\s*인\s*명\s*\(\s*단\s*체\s*명\s*\)|법\s*인\s*명|상\s*호\s*\(\s*법\s*인\s*명\s*\)|상\s*호|대\s*표\s*자\s*(?:성\s*명|명)?|성\s*명|사\s*업\s*장\s*(?:소\s*재\s*지|주\s*소)|상\s*세\s*주\s*소|(?:회\s*사\s*|사\s*업\s*장\s*)?대\s*표\s*(?:전\s*화\s*)?번\s*호|전\s*화\s*번\s*호|업\s*태|종\s*목|개\s*업\s*(?:연\s*월\s*일|일\s*자|일)|생\s*년\s*월\s*일|법\s*인\s*등\s*록\s*번\s*호|사\s*업\s*의\s*종\s*류|본\s*점\s*소\s*재\s*지|발\s*급\s*사\s*유|사\s*업\s*자\s*단\s*위\s*과\s*세|공\s*동\s*사\s*업\s*자|팩\s*스(?:\s*번\s*호)?|전\s*자\s*우\s*편\s*주\s*소)',
    );
    String? key(String label) {
      final compact = label.replaceAll(RegExp(r'\s'), '');
      if (compact == '등록번호' || compact == '사업자등록번호') {
        return 'businessNumber';
      }
      if (compact.startsWith('개업')) return 'openedOn';
      if (compact == '상세주소') return 'companyAddressDetail';
      if (compact.contains('대표번호') || compact.endsWith('전화번호')) {
        return 'companyPhone';
      }
      if (compact.startsWith('상호') || compact.startsWith('법인명')) {
        return 'company';
      }
      if (compact.startsWith('대표자') || compact == '성명') return 'owner';
      if (compact.startsWith('사업장')) return 'companyAddress';
      if (compact == '업태') return 'businessType';
      if (compact == '종목') return 'businessItem';
      return null;
    }

    final lines = text
        .replaceAll('\r', '')
        .split('\n')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    for (var i = 0; i < lines.length; i++) {
      final matches = labels.allMatches(lines[i]).toList();
      for (var j = 0; j < matches.length; j++) {
        final field = key(matches[j].group(0)!);
        if (field == null) continue;
        var value = lines[i]
            .substring(
              matches[j].end,
              j + 1 < matches.length ? matches[j + 1].start : null,
            )
            .replaceFirst(RegExp(r'^[\s:：·.\-]+'), '')
            .trim();
        if (value.isEmpty &&
            j == matches.length - 1 &&
            i + 1 < lines.length &&
            !labels.hasMatch(lines[i + 1])) {
          value = lines[i + 1].replaceFirst(RegExp(r'^[\s:：·.\-]+'), '').trim();
        }
        if (field == 'openedOn') {
          final match = RegExp(
            r'^(\d{4})(?:\s*[년./-]\s*|\s+)(\d{1,2})(?:\s*[월./-]\s*|\s+)(\d{1,2})(?!\d)|^(\d{4})(\d{2})(\d{2})(?!\d)',
          ).firstMatch(value);
          if (match == null) continue;
          final year = int.parse((match[1] ?? match[4])!);
          final month = int.parse((match[2] ?? match[5])!);
          final day = int.parse((match[3] ?? match[6])!);
          final date = DateTime.utc(year, month, day);
          if (year == 0 ||
              date.year != year ||
              date.month != month ||
              date.day != day) {
            continue;
          }
          value =
              '${year.toString().padLeft(4, '0')}'
              '${month.toString().padLeft(2, '0')}'
              '${day.toString().padLeft(2, '0')}';
        } else if (field == 'companyPhone') {
          final phone = _parseCompanyPhone(value);
          if (phone == null) continue;
          value = phone;
        }
        if (field == 'businessNumber') {
          final number = RegExp(
            r'(\d{3})[\s\-‐‑–]*(\d{2})[\s\-‐‑–]*(\d{5})(?!\d)',
          ).firstMatch(value);
          if (number == null) continue;
          value = '${number[1]}-${number[2]}-${number[3]}';
        }
        if (value.isNotEmpty &&
            value.length <= (field == 'companyAddress' ? 300 : 150)) {
          result.putIfAbsent(field, () => value);
        }
      }
    }
    // A clearly formatted number may be recognised without its label.
    final number = RegExp(
      r'(?<!\d)(\d{3})\s*[-‐‑–]\s*(\d{2})\s*[-‐‑–]\s*(\d{5})(?!\d)',
    ).firstMatch(text);
    if (number != null) {
      result.putIfAbsent(
        'businessNumber',
        () => '${number[1]}-${number[2]}-${number[3]}',
      );
    }
    final address = result['companyAddress'];
    if (address != null && !result.containsKey('companyAddressDetail')) {
      final detail = RegExp(
        r'(?:,\s*|\s+)((?:(?:지하\s*)?\d+\s*층|\d+\s*(?:동|호실?))(?:\s*,?\s*(?:(?:지하\s*)?\d+\s*층|\d+\s*(?:동|호실?)))*)$',
      ).firstMatch(address);
      if (detail != null) {
        result['companyAddress'] = address.substring(0, detail.start).trim();
        result['companyAddressDetail'] = detail[1]!;
      }
    }
    return BusinessDocumentFields(result);
  }
}

class BusinessDocumentScanner {
  static const _channel = MethodChannel('allcheck/platform');
  bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<BusinessDocumentFields?> scan({required bool camera}) async {
    if (!supported) throw StateError('사업자등록증 자동 인식은 Android 앱에서 지원합니다.');
    try {
      final picker = ImagePicker();
      final lost = await picker.retrieveLostData();
      if (lost.exception != null) {
        throw StateError('이전 사진을 복구하지 못했습니다. 다시 선택해 주세요.');
      }
      final recovered = lost.files;
      final image = recovered?.isNotEmpty == true
          ? recovered!.first
          : await picker.pickImage(
              source: camera ? ImageSource.camera : ImageSource.gallery,
              maxWidth: 2600,
              imageQuality: 95,
            );
      if (image == null) return null;
      final text = await _channel.invokeMethod<String>(
        'recognizeBusinessDocument',
        {'path': image.path},
      );
      return BusinessDocumentFields.parse(text ?? '');
    } on PlatformException {
      throw StateError('사업자등록증을 읽지 못했습니다. 밝고 선명하게 다시 촬영하거나 직접 입력해 주세요.');
    } on MissingPluginException {
      throw StateError('자동 인식을 사용할 수 없습니다. 사업자 정보를 직접 입력해 주세요.');
    }
  }
}
