' TEST_MODE : COMPILE_ONLY_FAIL
/'
	Un vector CONST nu poate fi destinația lui +=.
'/
sub f( byref a as const __m128, byref b as const __m128 )
	a += b
end sub
