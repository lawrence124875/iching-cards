import 'package:flutter_test/flutter_test.dart';
import 'package:iching_cards/core/iching/hexagram_relations.dart';

void main() {
  test('互卦：乾坤為自己，既濟未濟互為互卦，謙卦互卦為解', () {
    expect(HexagramRelations.hu(1), 1);
    expect(HexagramRelations.hu(2), 2);
    expect(HexagramRelations.hu(63), 64);
    expect(HexagramRelations.hu(64), 63);
    expect(HexagramRelations.hu(15), 40);
    expect(HexagramRelations.hu(3), 23); // 屯 → 剝
  });

  test('錯卦：陰陽全反，永遠不是本卦，且互為錯卦', () {
    expect(HexagramRelations.cuo(1), 2);
    expect(HexagramRelations.cuo(15), 10); // 謙 ↔ 履
    expect(HexagramRelations.cuo(63), 64);
    for (var n = 1; n <= 64; n++) {
      expect(HexagramRelations.cuo(n), isNot(n));
      expect(HexagramRelations.cuo(HexagramRelations.cuo(n)), n);
    }
  });

  test('綜卦：上下顛倒；八個對稱卦是自己', () {
    expect(HexagramRelations.zong(3), 4); // 屯 ↔ 蒙
    expect(HexagramRelations.zong(15), 16); // 謙 ↔ 豫
    expect(HexagramRelations.zong(11), 12);
    final self = [for (var n = 1; n <= 64; n++) if (HexagramRelations.isSelfZong(n)) n];
    expect(self, [1, 2, 27, 28, 29, 30, 61, 62]);
    for (var n = 1; n <= 64; n++) {
      expect(HexagramRelations.zong(HexagramRelations.zong(n)), n);
    }
  });

  test('文王卦序兩兩一對：非對稱卦的綜卦就是配對的另一卦', () {
    for (var n = 1; n <= 64; n += 2) {
      if (HexagramRelations.isSelfZong(n)) {
        expect(HexagramRelations.cuo(n), n + 1);
      } else {
        expect(HexagramRelations.zong(n), n + 1);
      }
    }
  });
}
