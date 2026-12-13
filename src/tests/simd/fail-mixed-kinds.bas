' TEST_MODE : COMPILE_ONLY_FAIL
/'
	__m128 și __m128d sunt tipuri diferite: nu există conversie implicită
	între lane-uri single și double.
'/
dim as __m128 a
dim as __m128d b
dim as __m128 c = a + b
