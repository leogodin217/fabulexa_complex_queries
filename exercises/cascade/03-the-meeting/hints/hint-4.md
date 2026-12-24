# Hint 4: the delivery charges, and a bridge that does not close

**The delivery charges.** This is the smallest of the queries. One table, no join: the
sum of `delivery_charge_cents` in `dim_invoice`, by the month of the bill. Take all the
bills of the month, also those for orders of an earlier month.

`dim_order` has a column with the same name. The charges are the same, but there you would
count them in the month of the order. You are explaining Philip's number, so take his
day.

**The bridge does not close?** Do one month at a time, and go through it from left to
right:

1. Is Desmond's number the one from step 1?
2. Billed later is taken away, the other two are added.
3. Is what is left over the same as one of your amounts, or twice as much? Then that
   one is missing, or has the wrong sign.
4. Is only a little left over, between $60 and $120? Then the delivery charges of some bills are
   in it twice: once in 2b and once in 2c.

Next: hint 5 is about step 3.
