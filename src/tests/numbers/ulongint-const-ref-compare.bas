' TEST_MODE : COMPILE_AND_RUN_OK

'' gas64 compared two ULONGINTs read through a CONST reference as SIGNED: the
'' unsigned test looked at the operand types exactly, and the CONST bit made
'' them miss, so a value with bit 63 set looked smaller.  (Found by DecimalKit.)

#define assert_(e) if (e) = 0 then fb_Assert(__FILE__, __LINE__, __FUNCTION__, #e)

type T
	as ulongint hi, lo
end type

function LtRefConst( byref x as const ulongint, byref y as const ulongint ) as boolean
	return x < y
end function

function GeRefConst( byref x as const ulongint, byref y as const ulongint ) as boolean
	return x >= y
end function

function LtUdt( byref a as const T, byref b as const T ) as boolean
	return a.lo < b.lo
end function

function LtUint( byref x as const uinteger, byref y as const uinteger ) as boolean
	return x < y
end function

dim as ulongint big = &hD5BC2F00C399DD80ull, small = &h2829FA28A70ADB77ull
dim as T a, b
a.lo = big : b.lo = small

assert_( LtRefConst( big, small ) = false )
assert_( LtRefConst( small, big ) = true )
assert_( GeRefConst( big, small ) = true )
assert_( LtUdt( a, b ) = false )
assert_( LtUdt( b, a ) = true )
assert_( LtUint( cuint( big ), cuint( small ) ) = (cuint( big ) < cuint( small )) )
