// A view class may not own anything: "an owning field in a view class". A parser that borrows its
// configuration and owns its own work state (cxxopts' OptionParser: a const reference to the option map
// plus vectors and maps it fills) is a common, safe shape: the owned fields die with the view and hold no
// borrow. The port copies the option map into OptionParser instead (one copy per parse).
#include <string>
#include <vector>

class [[gsl::Pointer]] Parser {
public:
  explicit Parser(const std::vector<std::string> &names [[clang::lifetimebound]]) : names_(names) {}
  void parse(const std::string &arg) {
    for (const auto &n : names_)
      if (n == arg)
        seen_.push_back(n);
  }
  std::size_t count() const { return seen_.size(); }

private:
  const std::vector<std::string> &names_;
  std::vector<std::string> seen_; // error: an owning field in a view class
};

int main() {
  std::vector<std::string> names{"a", "b"};
  Parser p(names);
  p.parse("a");
  return p.count() == 1 ? 0 : 1;
}
