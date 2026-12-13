' TEST_MODE : COMPILE_ONLY_FAIL
/'
	Un __m256 și un __m128 nu se pot combina: vectori de mărimi diferite.
'/
dim as __m256 a
dim as __m128 b
dim as __m256 c = a + b
