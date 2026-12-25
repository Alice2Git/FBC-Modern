' TEST_MODE : COMPILE_AND_RUN_OK

'' 64 de instanțieri una din corpul celeilalte, cât permite -maxinstdepth.
''
'' Contextele lexerului aveau 17 locuri, câte cer includerile: la 17 instanțieri
'' imbricate compilatorul cădea. Când lanțul trecea prin parametrii metodelor se oprea
'' și mai devreme, după 8, cu error 27: tipul fiecărui parametru era numărat ca un tip
'' de procedură imbricat.

#define assert_(e) if (e) = 0 then fb_Assert(__FILE__, __LINE__, __FUNCTION__, #e)

'' F: lanț prin câmpuri; P: lanț prin parametrii metodelor
type F1( of T )
	v as T
	n( 0 to 1 ) as T
end type

type P1( of T )
	v as T
	declare function Sum( byval k as T ) as T
end type
function P1( of T ).Sum( byval k as T ) as T
	return this.v + k
end function

#macro LEVEL( lv, prev )
type F##lv( of T )
	v as F##prev( of T )
	n as T
end type
type P##lv( of T )
	v as T
	declare function Sum( byref p as P##prev( of T ), byval k as T ) as T
end type
function P##lv( of T ).Sum( byref p as P##prev( of T ), byval k as T ) as T
	return this.v + p.v + k
end function
#endmacro

LEVEL( 2, 1 )
LEVEL( 3, 2 )
LEVEL( 4, 3 )
LEVEL( 5, 4 )
LEVEL( 6, 5 )
LEVEL( 7, 6 )
LEVEL( 8, 7 )
LEVEL( 9, 8 )
LEVEL( 10, 9 )
LEVEL( 11, 10 )
LEVEL( 12, 11 )
LEVEL( 13, 12 )
LEVEL( 14, 13 )
LEVEL( 15, 14 )
LEVEL( 16, 15 )
LEVEL( 17, 16 )
LEVEL( 18, 17 )
LEVEL( 19, 18 )
LEVEL( 20, 19 )
LEVEL( 21, 20 )
LEVEL( 22, 21 )
LEVEL( 23, 22 )
LEVEL( 24, 23 )
LEVEL( 25, 24 )
LEVEL( 26, 25 )
LEVEL( 27, 26 )
LEVEL( 28, 27 )
LEVEL( 29, 28 )
LEVEL( 30, 29 )
LEVEL( 31, 30 )
LEVEL( 32, 31 )
LEVEL( 33, 32 )
LEVEL( 34, 33 )
LEVEL( 35, 34 )
LEVEL( 36, 35 )
LEVEL( 37, 36 )
LEVEL( 38, 37 )
LEVEL( 39, 38 )
LEVEL( 40, 39 )
LEVEL( 41, 40 )
LEVEL( 42, 41 )
LEVEL( 43, 42 )
LEVEL( 44, 43 )
LEVEL( 45, 44 )
LEVEL( 46, 45 )
LEVEL( 47, 46 )
LEVEL( 48, 47 )
LEVEL( 49, 48 )
LEVEL( 50, 49 )
LEVEL( 51, 50 )
LEVEL( 52, 51 )
LEVEL( 53, 52 )
LEVEL( 54, 53 )
LEVEL( 55, 54 )
LEVEL( 56, 55 )
LEVEL( 57, 56 )
LEVEL( 58, 57 )
LEVEL( 59, 58 )
LEVEL( 60, 59 )
LEVEL( 61, 60 )
LEVEL( 62, 61 )
LEVEL( 63, 62 )
LEVEL( 64, 63 )

sub test( )
	dim f as F64( of short )
	assert_( sizeof( f ) = (3 + 63) * sizeof( short ) )
	f.v.n = 5
	f.n = 6
	assert_( f.v.n = 5 )
	assert_( f.n = 6 )

	dim p as P64( of long )
	dim q as P63( of long )
	dim r as P1( of long )
	p.v = 1
	q.v = 20
	r.v = 7
	assert_( p.Sum( q, 300 ) = 321 )
	assert_( r.Sum( 4 ) = 11 )
end sub

test( )
