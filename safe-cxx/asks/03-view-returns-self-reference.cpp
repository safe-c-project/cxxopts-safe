// A view class cannot return a reference to itself: "returning a non-const reference to a reference,
// pointer, view or iterator". Every iterator's prefix operator++ returns *this by reference, and builder
// chains (adder("a")("b")) do too. The reference names the view object, a local of the caller, which the
// checker already tracks as a borrow of that object; it does not let the caller reach what the view
// borrows any longer than the view itself. The port returns copies instead (ParseResult::Iterator::operator++,
// OptionAdder::operator()), which changes ++(++it) and Iterator &r = ++it.
#include <cstddef>
#include <vector>

class [[gsl::Pointer]] Iter {
public:
  explicit Iter(const std::vector<int> &v [[clang::lifetimebound]]) : v_(v) {}
  Iter &operator++() { // error: returning a non-const reference to a reference, pointer, view or iterator
    ++i_;
    return *this;
  }
  int operator*() const { return v_[i_]; }

private:
  const std::vector<int> &v_;
  std::size_t i_ = 0;
};

int main() {
  std::vector<int> v{1, 2};
  Iter it(v);
  ++it;
  return *it == 2 ? 0 : 1;
}
