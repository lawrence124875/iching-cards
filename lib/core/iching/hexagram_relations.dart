import 'hexagram_table.dart';

/// 卦與卦的關係（0.16：互卦、錯卦、綜卦），全部由六爻計算，不另存資料。
/// lines 一律由下而上（初爻在前），true＝陽。
class HexagramRelations {
  HexagramRelations._();

  /// 互卦：二、三、四爻為下卦，三、四、五爻為上卦。
  static int hu(int number) {
    final l = HexagramTable.byNumber(number).lines;
    return HexagramTable.numberFromLines([l[1], l[2], l[3], l[2], l[3], l[4]]);
  }

  /// 錯卦（旁通）：六爻陰陽全部相反。不會與本卦相同。
  static int cuo(int number) =>
      HexagramTable.numberFromLines([for (final y in HexagramTable.byNumber(number).lines) !y]);

  /// 綜卦（反卦）：整卦上下顛倒。乾、坤、頤、大過、坎、離、中孚、小過倒過來仍是本卦。
  static int zong(int number) =>
      HexagramTable.numberFromLines(HexagramTable.byNumber(number).lines.reversed.toList());

  /// 綜卦與本卦相同（上下對稱的八個卦）。
  static bool isSelfZong(int number) => zong(number) == number;
}
