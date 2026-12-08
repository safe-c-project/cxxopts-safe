// shared_from_this() is refused as "not on the Safe C++ library list". It is safe: it returns an owning
// std::shared_ptr (or throws std::bad_weak_ptr when no shared_ptr owns the object), so the result cannot
// dangle. cxxopts' Value builders (value<int>()->default_value("1")) return it; the port routes the call
// through one __unsafe helper (Value::self).
#include <memory>

struct Value : std::enable_shared_from_this<Value> {
  int n = 1;
  std::shared_ptr<const Value> self() const {
    return shared_from_this(); // error: 'shared_from_this' is not allowed in Safe C++
  }
};

int main() {
  std::shared_ptr<const Value> v = std::make_shared<const Value>();
  return v->self()->n == 1 ? 0 : 1;
}
