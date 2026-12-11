' TEST_MODE : COMPILE_AND_RUN_OK

'' A variable declared inside EXTERN "C" ... END EXTERN within a namespace links
'' under its plain (or ALIAS) name, as a procedure there always did.  It used to
'' be decorated with the namespace (_ZN1N7environE) and failed to link.

#define assert_(e) if (e) = 0 then fb_Assert(__FILE__, __LINE__, __FUNCTION__, #e)

extern "C"
	dim shared nsvar_impl as long = 42
end extern

namespace N
	extern "C"
		extern v alias "nsvar_impl" as long
		extern nsvar_impl as long
	end extern
end namespace

assert_( N.v = 42 )
N.v = 7
assert_( nsvar_impl = 7 )
assert_( N.nsvar_impl = 7 )
