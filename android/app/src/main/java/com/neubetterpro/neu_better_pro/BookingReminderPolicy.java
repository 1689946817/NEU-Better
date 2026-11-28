package com.neubetterpro.neu_better_pro;

/** Account and time checks shared by scheduling, restore and delivery. */
public final class BookingReminderPolicy {
  private BookingReminderPolicy() {}
  public static boolean validAccount(String account) {
    return account != null && account.matches("[a-f0-9]{64}");
  }
  public static boolean restore(String active, String account, long at, long now) {
    return validAccount(account) && account.equals(active) && at > now;
  }
  public static boolean deliver(String active, String account, long storedAt, long alarmAt, long now) {
    return validAccount(account) && account.equals(active) && storedAt > 0
        && storedAt == alarmAt && now >= storedAt;
  }
}
