/// The number on the menu bar icon: exact up to 99, "99+" from 100.
public enum BadgeText {
  public static func text(for count: Int) -> String {
    count > 99 ? "99+" : String(max(count, 0))
  }
}
