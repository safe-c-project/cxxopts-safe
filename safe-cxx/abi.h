/* Forced into every plain translation unit of the checked build (safe-cxx-gate.sh), so plain
   files build with the libc++ settings that -fsafe-cxx turns on in checked
   files (it predefines these and refuses a redefinition). Bounded iterators
   change the layout of anything holding an iterator, so mixing would break
   the ABI between checked and plain files without a link error. */
#ifndef __SAFE_CXX__
#define _LIBCPP_ABI_BOUNDED_ITERATORS 1
#define _LIBCPP_ABI_BOUNDED_ITERATORS_IN_OPTIONAL 1
#define _LIBCPP_ABI_BOUNDED_ITERATORS_IN_STD_ARRAY 1
#define _LIBCPP_ABI_BOUNDED_ITERATORS_IN_STRING 1
#define _LIBCPP_ABI_BOUNDED_ITERATORS_IN_VECTOR 1
#define _LIBCPP_HARDENING_MODE _LIBCPP_HARDENING_MODE_FAST
#endif
