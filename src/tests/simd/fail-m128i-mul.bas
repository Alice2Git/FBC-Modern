' TEST_MODE : COMPILE_ONLY_FAIL
/'
	__m128i nu are înmulțire: SSE2 nu are înmulțire pe 32 de biți întregi.
'/
dim as __m128i a, b
dim as __m128i c = a * b
