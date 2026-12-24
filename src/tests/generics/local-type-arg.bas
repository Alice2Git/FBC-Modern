' TEST_MODE : COMPILE_AND_RUN_OK

'' Un TYPE sau ENUM declarat într-o procedură, folosit ca argument de tip.
''
'' Instanțierea trăiește mai mult decât procedura: corpurile generice se compilează
'' la următoarea instrucțiune de la nivel de modul.  Tipul local era deja șters
'' atunci (segfault în compilator, pe orice backend), pe gcc structura lui era
'' declarată doar în funcția C a procedurii, iar 'Box( of L )' scris de două ori
'' dădea două tipuri diferite (error 181 la atribuire).

#include once "fb/array.bi"

#define assert_(e) if (e) = 0 then fb_Assert(__FILE__, __LINE__, __FUNCTION__, #e)

'' ---- genericele ------------------------------------------------------------

function SizeAndA( of T )( byref x as T ) as long
	dim y as T = x
	return sizeof( T ) * 100 + y.a
end function

function Id( of T )( byval x as T ) as T
	return x
end function

type Box( of T )
	as T v
	declare function Get( ) as T
	declare sub Set( byref x as const T )
end type

function Box( of T ).Get( ) as T
	return this.v
end function

sub Box( of T ).Set( byref x as const T )
	this.v = x
end sub

'' un generic care îl instanțiază pe altul cu același tip local
function Twice( of T )( byref x as T ) as long
	dim b as Box( of T )
	b.Set( x )
	return SizeAndA( b.v ) + SizeAndA( x )
end function

'' ---- procedură generică: dedusă și cu ( of ) -------------------------------

sub TestProc( )
	type L
		a as long
		b as long
	end type
	dim q as L
	q.a = 5
	assert_( SizeAndA( q ) = 805 )
	assert_( SizeAndA( of L )( q ) = 805 )
	assert_( Id( q ).a = 5 )
	assert_( Id( @q )->a = 5 )
	assert_( Twice( q ) = 1610 )
end sub

'' același nume de tip, altă procedură: alt tip, altă instanțiere
sub TestSameName( )
	type L
		z( 0 to 2 ) as long
		a as long
	end type
	dim q as L
	q.a = 7
	assert_( SizeAndA( q ) = 1607 )
	assert_( Twice( q ) = 3214 )
end sub

'' ---- tip generic: metode, același tip la fiecare mențiune -------------------

sub TestType( )
	type L
		a as long
	end type
	dim x as Box( of L ), y as Box( of L )
	dim q as L
	q.a = 3
	x.Set( q )
	y = x
	assert_( y.Get( ).a = 3 )
	#if typeof( x ) = typeof( Box( of L ) )
		assert_( -1 )
	#else
		#error Box( of L ) nu e un singur tip
	#endif
end sub

'' ---- tipuri locale legate între ele -----------------------------------------

sub TestNested( )
	type K
		n( 0 to 1 ) as short
	end type
	type FwdM as M
	type L
		k as K
		nxt as L ptr
		m as FwdM ptr
		a as long
		fn as function( byref x as K ) as long
	end type
	type M
		z as double
	end type

	'' folosit înainte de instanțiere, deci pe gcc e emis din corpul procedurii
	dim k0 as K
	k0.n( 1 ) = 9
	dim m0 as M
	m0.z = 1.5

	dim q as L
	q.a = 1
	q.k = k0
	q.m = @m0
	dim b as Box( of L )
	b.Set( q )
	assert_( b.Get( ).k.n( 1 ) = 9 )
	assert_( b.Get( ).m->z = 1.5 )
	assert_( b.Get( ).fn = 0 )

	scope
		type Inner
			l as L
			a as long
		end type
		dim i as Inner
		i.a = 2
		i.l = q
		assert_( Id( i ).l.k.n( 1 ) = 9 )
		assert_( SizeAndA( i ) = sizeof( Inner ) * 100 + 2 )
	end scope
end sub

'' ---- ENUM, pointer la procedură cu un tip local în semnătură ----------------

sub TestEnumProcPtr( )
	enum E
		e1 = 1
		e2 = 7
	end enum
	dim v as E = e2
	assert_( Id( v ) = e2 )
	dim b as Box( of E )
	b.Set( v )
	assert_( b.Get( ) = e2 )

	type L
		a as long
	end type
	dim f as function( byref x as L ) as long = 0
	assert_( Id( f ) = 0 )
end sub

'' ---- container, chemat de două ori -------------------------------------------

sub TestArray( )
	type L
		a as long
		b as double
	end type
	dim v as FB.Array( of L )
	dim q as L
	for i as long = 1 to 20
		q.a = i
		q.b = i / 2
		v.Push( q )
	next
	dim w as FB.Array( of L )
	w = v
	assert_( w.Count( ) = 20 )
	dim as double total = 0
	for each it as L in w
		total += it.a + it.b
	next
	assert_( total = 315 )

	'' tablou dinamic local într-un scope, apoi altul în afara lui
	scope
		dim d1( ) as L
		redim d1( 0 to 1 )
		d1( 1 ) = q
		assert_( d1( 1 ).a = 20 )
	end scope
	dim d2( ) as L
	redim d2( 0 to 1 )
	d2( 1 ) = q
	assert_( d2( 1 ).b = 10 )
end sub

'' ---- TYPE local în corpul unui generic ----------------------------------------

function PairSize( of T )( byval x as T ) as long
	type Pr
		a as T
		b as T
	end type
	dim b as Box( of Pr )
	b.v.b = x
	return sizeof( Pr ) * 100 + b.Get( ).b
end function

'' ---- procedură privată, în namespace -------------------------------------------

namespace N
	private sub TestPrivate( )
		type L
			a as long
			f as function( byval x as long ) as long
		end type
		dim q as L
		q.a = 4
		assert_( SizeAndA( q ) = sizeof( L ) * 100 + 4 )
	end sub
end namespace

TestProc( )
TestSameName( )
TestType( )
TestNested( )
TestEnumProcPtr( )
TestArray( )
TestArray( )
assert_( PairSize( cshort( 3 ) ) = 403 )
assert_( PairSize( 2.0 ) = 1602 )
N.TestPrivate( )

'' ---- într-un SCOPE de la nivel de modul ------------------------------------------

scope
	type L
		a as long
		b as long
	end type
	dim q as L
	q.a = 1
	assert_( SizeAndA( q ) = 801 )
	dim b as Box( of L )
	b.Set( q )
	assert_( b.Get( ).a = 1 )
end scope
