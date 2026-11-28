package com.neubetterpro.neu_better_pro;

/** Standalone policy test: run with javac/java, requires no Android runtime. */
public class BookingReminderPolicyTest {
  public static void main(String[] args) {
    String a = "a".repeat(64), b = "b".repeat(64);
    check(BookingReminderPolicy.validAccount(a), "hashed account accepted");
    check(!BookingReminderPolicy.validAccount("20260001"), "raw identity rejected");
    check(!BookingReminderPolicy.validAccount(null), "null rejected");
    check(BookingReminderPolicy.restore(a, a, 200, 100), "future restored");
    check(!BookingReminderPolicy.restore(a, b, 200, 100), "other account blocked");
    check(!BookingReminderPolicy.restore("", a, 200, 100), "logout blocked");
    check(!BookingReminderPolicy.restore(a, a, 100, 100), "due skipped on restore");
    check(!BookingReminderPolicy.restore(a, a, 99, 100), "past skipped on restore");
    check(BookingReminderPolicy.deliver(a, a, 100, 100, 100), "due delivered");
    check(BookingReminderPolicy.deliver(a, a, 100, 100, 500), "inexact late delivered");
    check(!BookingReminderPolicy.deliver(a, a, 200, 100, 100), "replaced alarm blocked");
    check(!BookingReminderPolicy.deliver(a, b, 100, 100, 100), "wrong account blocked");
    check(!BookingReminderPolicy.deliver(a, a, 100, 100, 99), "early blocked");
    System.out.println("13 booking reminder policy checks passed");
  }
  static void check(boolean condition, String name) {
    if (!condition) throw new AssertionError(name);
  }
}
