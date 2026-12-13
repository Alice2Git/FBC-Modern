' TEST_MODE : COMPILE_ONLY_FAIL
/'
	Operatorii pe biți există doar pentru __m128i.
'/
dim as __m128 a, b
dim as __m128 c = a and b
