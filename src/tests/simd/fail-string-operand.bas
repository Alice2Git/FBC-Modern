' TEST_MODE : COMPILE_ONLY_FAIL
/'
	Doar scalarii numerici se multiplică pe lane-uri.
'/
dim as __m128 a
dim as string s = "2"
dim as __m128 c = a * s
