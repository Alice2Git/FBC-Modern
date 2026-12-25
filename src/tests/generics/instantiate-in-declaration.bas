' TEST_MODE : COMPILE_AND_RUN_OK

'' O declarație își păstrează numele, dimensiunile și ALIAS-ul când tipul sau o
'' expresie din ea instanțiază un generic.
''
'' Parserul le ținea în buffere STATIC, iar corpul genericului, citit chiar atunci,
'' trecea prin aceleași funcții și le suprascria: 'b2 as Box( of long )' declara un
'' câmp cu numele ultimului câmp din Box, iar limitele unui array puteau opri
'' compilatorul cu segfault.
''
'' Fiecare caz cere alt argument de tip: o instanțiere din cache nu mai citește corpul.

#define assert_(e) if (e) = 0 then fb_Assert(__FILE__, __LINE__, __FUNCTION__, #e)

'' Corpul are tot ce poate suprascrie o declarație din jur
type Box( of T )
	const BC = 3
	enum BE
		be1 = 1
	end enum
	arr( 5 to 6 ) as T
	static sv( 7 to 9 ) alias "gen_decl_box_sv" as long
	declare sub m alias "gen_decl_box_m"( byval pbox as integer = 1 )
	v as T
end type

sub Box( of T ).m( byval pbox as integer )
	this.v = cast( T, pbox )
end sub

'' ---- câmpuri ---------------------------------------------------------------------

type Q1 : b2 as Box( of long ) : end type

'' înainte, al doilea câmp era 'Duplicated definition'
type Q2 : b1 as Box( of byte ) : b2 as Box( of short ) : end type

type Q3
	v as double
	a( 0 to 2, 1 to 4 ) as Box( of ubyte )
	dim d as Box( of ushort )
	redim r( 3 to 8 ) as Box( of ulong )
	as Box( of longint ) m1, m2( 2 to 3 )
end type

'' instanțiere într-o limită; înainte, segfault în compilator
type Q4
	c( 1 to 4, 0 to sizeof( Box( of ulongint ) )-1 ) as byte
	as byte e( 0 to sizeof( Box( of single ) )-1 ), f( 1 to 2 )
end type

'' instanțiere în alt corp generic
type Outer( of T )
	o1 as Box( of T ptr )
	o2 as T
end type
type Q5 : x1 as Outer( of long ) : x2 as Outer( of short ) : end type

sub testFields( )
	dim q1_ as Q1
	q1_.b2.v = 5
	assert_( q1_.b2.v = 5 )
	assert_( offsetof( Q1, b2 ) = 0 )
	assert_( sizeof( q1_.b2 ) = 12 )

	dim q2_ as Q2
	assert_( sizeof( q2_.b1 ) = 3 )
	assert_( sizeof( q2_.b2 ) = 6 )
	assert_( offsetof( Q2, b2 ) = 4 )

	dim q3_ as Q3
	assert_( sizeof( q3_.v ) = 8 )
	assert_( lbound( q3_.a, 1 ) = 0 )
	assert_( ubound( q3_.a, 1 ) = 2 )
	assert_( lbound( q3_.a, 2 ) = 1 )
	assert_( ubound( q3_.a, 2 ) = 4 )
	assert_( ubound( q3_.a, 0 ) = 2 )
	assert_( sizeof( q3_.d ) = 6 )
	assert_( lbound( q3_.r ) = 3 )
	assert_( ubound( q3_.r ) = 8 )
	assert_( sizeof( q3_.m1 ) = 24 )
	assert_( lbound( q3_.m2 ) = 2 )
	assert_( ubound( q3_.m2 ) = 3 )

	dim q4_ as Q4
	assert_( lbound( q4_.c, 1 ) = 1 )
	assert_( ubound( q4_.c, 1 ) = 4 )
	assert_( lbound( q4_.c, 2 ) = 0 )
	assert_( ubound( q4_.c, 2 ) = 23 )
	assert_( ubound( q4_.e ) = 11 )
	assert_( lbound( q4_.f ) = 1 )
	assert_( ubound( q4_.f ) = 2 )

	dim q5_ as Q5
	assert_( sizeof( q5_.x1.o1 ) = 3 * sizeof( any ptr ) )
	assert_( sizeof( q5_.x1.o2 ) = 4 )
	assert_( sizeof( q5_.x2.o2 ) = 2 )
end sub

'' ---- CONST, ENUM, TYPE ... AS ----------------------------------------------------

const C1 = sizeof( Box( of byte ptr ) )
const C2 as typeof( Box( of ubyte ptr ).BC ) = 4, C3 = 5

enum E1
	E1_A = sizeof( Box( of short ptr ) )
	E1_B
end enum

type A1 as long, A2 as Box( of ushort ptr )

sub testConsts( )
	assert_( C1 = 3 * sizeof( any ptr ) )
	assert_( C2 = 4 )
	assert_( C3 = 5 )
	assert_( E1_A = 3 * sizeof( any ptr ) )
	assert_( E1_B = E1_A + 1 )
	assert_( sizeof( A1 ) = 4 )
	assert_( sizeof( A2 ) = 3 * sizeof( any ptr ) )
end sub

'' ---- variabile -------------------------------------------------------------------

dim shared s1( 1 to 4 ) as Box( of long ptr )

sub testVars( )
	assert_( lbound( s1 ) = 1 )
	assert_( ubound( s1 ) = 4 )

	dim l1( 0 to 2, 1 to 5 ) as Box( of ulong ptr )
	assert_( ubound( l1, 1 ) = 2 )
	assert_( lbound( l1, 2 ) = 1 )
	assert_( ubound( l1, 2 ) = 5 )

	redim r1( 2 to 6 ) as Box( of longint ptr )
	assert_( lbound( r1 ) = 2 )
	assert_( ubound( r1 ) = 6 )

	dim n as integer = 4
	redim r2( n to n+3 ) as Box( of ulongint ptr )
	assert_( lbound( r2 ) = 4 )
	assert_( ubound( r2 ) = 7 )

	dim b1( 1 to 4, 0 to sizeof( Box( of single ptr ) )-1 ) as byte
	assert_( ubound( b1, 1 ) = 4 )
	assert_( ubound( b1, 2 ) = 3 * sizeof( any ptr ) - 1 )

	static t1 as Box( of double ptr )
	assert_( sizeof( t1 ) = 3 * sizeof( any ptr ) )

	var v1 = sizeof( Box( of string ptr ) )
	assert_( v1 = 3 * sizeof( any ptr ) )
end sub

'' ---- parametri -------------------------------------------------------------------

function P1 _
	( _
		byval p as long, _
		byref q as Box( of byte ptr ptr ), _
		byval r as long = sizeof( Box( of ubyte ptr ptr ) ) _
	) as long
	q.m( p )
	return cint( q.v ) + r
end function

sub testParams( )
	dim x as Box( of byte ptr ptr )
	assert_( P1( 7, x ) = 7 + 3 * sizeof( any ptr ) )
	assert_( P1( 7, x, 1 ) = 8 )
end sub

'' ---- ALIAS -----------------------------------------------------------------------
''
'' Numele din codul obiect se verifică printr-o a doua declarație cu același ALIAS:
'' dacă prima l-a pierdut, programul nu se leagă.

function AP1 alias "gen_decl_ap1"( byref x as Box( of short ptr ptr ) ) as long
	return 41
end function
declare function AP2 alias "gen_decl_ap1"( byref x as Box( of short ptr ptr ) ) as long

extern AV1 alias "gen_decl_av1" as Box( of ushort ptr ptr )
dim shared AV1 as Box( of ushort ptr ptr )
extern AV2 alias "gen_decl_av1" as Box( of ushort ptr ptr )

extern "c++"
	type AT1 alias "GenDeclAt1" extends Box( of long ptr ptr )
		w as long
	end type
	function AF1( byref x as AT1 ) as long
		return 43
	end function
end extern
declare function AF2 cdecl alias "_Z3AF1R10GenDeclAt1"( byref x as AT1 ) as long

sub testAliases( )
	dim x as Box( of short ptr ptr )
	dim y as AT1
	assert_( AP2( x ) = 41 )
	AV1.v = cast( ushort ptr ptr, 8 )
	assert_( AV2.v = cast( ushort ptr ptr, 8 ) )
	assert_( AF2( y ) = 43 )
end sub

testFields( )
testConsts( )
testVars( )
testParams( )
testAliases( )
