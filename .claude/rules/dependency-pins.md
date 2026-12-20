# Dependency Pins

A dependency held back, overridden, patched or installed from outside its
registry is a pin, kept only as long as its reason.

## The Rule

- Land every pin with an executable check in `checks/` that names the pin
  and its reason and fails from its `revisit=YYYY-MM-DD` date, at most 30
  days out.
- On the revisit date, drop the pin if its reason is gone, or set a new
  date and restate the reason.
<!-- audited: 0add6317c5a9 -->
