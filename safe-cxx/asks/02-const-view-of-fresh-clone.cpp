// A std::shared_ptr<Base> returned by a virtual clone() cannot be stored as std::shared_ptr<const Base>:
// "a const view of a std::shared_ptr that has a mutable owner". The checker cannot see that clone() makes a
// new object no one else owns, so this is a style cost, not a hole; the error suggests make_shared<const T>,
// which a virtual clone() returning shared_ptr<Base> (cxxopts' public Value interface) cannot use. Asked: a
// way for an API to promise a fresh owner (an attribute on the return, or API notes), or accepting a
// prvalue from std::make_shared returned through the call. The port wraps the conversion in one __unsafe
// helper (OptionDetails::make_const_storage).
#include <memory>

struct Base {
  virtual ~Base() = default;
  virtual std::shared_ptr<Base> clone() const = 0;
  virtual int get() const = 0;
};
struct Derived : Base {
  int x = 1;
  std::shared_ptr<Base> clone() const override { return std::make_shared<Derived>(*this); }
  int get() const override { return x; }
};

int main() {
  std::shared_ptr<const Base> proto = std::make_shared<const Derived>();
  std::shared_ptr<const Base> copy = proto->clone(); // error: a const view of a std::shared_ptr that has a mutable owner
  return copy->get() == 1 ? 0 : 1;
}
