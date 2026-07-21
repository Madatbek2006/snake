/// Целочисленная клетка сетки арены (координаты по X и Z).
class Cell {
  final int x;
  final int z;
  const Cell(this.x, this.z);

  @override
  bool operator ==(Object other) =>
      other is Cell && other.x == x && other.z == z;

  @override
  int get hashCode => x * 73856093 ^ z * 19349663;
}
