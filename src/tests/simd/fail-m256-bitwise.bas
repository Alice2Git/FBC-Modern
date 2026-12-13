' TEST_MODE : COMPILE_ONLY_FAIL
/'
	Operatorii pe biți există doar pentru __m128i, nu și pentru __m256.
'/
dim as __m256 a, b
dim as __m256 c = a or b
