' TEST_MODE : COMPILE_AND_RUN_OK

'' Corpul unui generic vede numele de unde e declarat, nu pe ale apelantului.
''
'' Reluarea corpului adăuga doar namespace-ul genericului la căutare, iar tot ce
'' era deschis la locul instanțierii rămânea în față: 'g as G' lua TYPE-ul local al
'' procedurii, sau pe cel din namespace-ul ei, în locul celui de lângă generic.
'' Fără niciun mesaj, doar cu alt tip de date.
''
'' Fiecare generic e instanțiat întâi din locul greșit: instanțierea rămâne în
'' cache, deci a doua cerere cu aceleași argumente n-ar mai testa nimic.

#define assert_(e) if (e) = 0 then fb_Assert(__FILE__, __LINE__, __FUNCTION__, #e)

'' ---- generice globale ------------------------------------------------------------

type G
	a( 0 to 9 ) as long
end type

enum EN
	EN_A = 5
end enum

const CC = 7

type H( of T )
	gf as G
	c( 0 to CC-1 ) as byte
	v as T
	declare function Mare( ) as long
end type

function H( of T ).Mare( ) as long
	dim q as G
	return sizeof( q ) + CC
end function

type HE( of T )
	e( 0 to EN.EN_A-1 ) as byte
	v as T
end type

type Deriv( of T ) extends G
	v as T
end type

'' instanțiere imbricată: H e cerut din corpul lui HN
type HN( of T )
	as H( of T ) h1
	as T v
end type

function F( of T )( byval x as T ) as long
	dim q as G
	return sizeof( q ) + CC
end function

'' tipul apare numai în antet
function FP( of T )( byval x as T, byval p as G ptr = 0 ) as long
	return sizeof( *p )
end function

'' procedură generică cerută din altă procedură generică
function FF( of T )( byval x as T ) as long
	dim h1 as HN( of T )
	return F( x ) + sizeof( h1.h1.gf )
end function

#macro VERIFICA_GLOBAL( T )
	scope
		dim h1 as H( of T ), he1 as HE( of T ), d1 as Deriv( of T ), hn1 as HN( of T )
		assert_( sizeof( h1.gf ) = 40 )
		assert_( ubound( h1.c ) = 6 )
		assert_( h1.Mare( ) = 47 )
		assert_( ubound( he1.e ) = 4 )
		assert_( sizeof( d1 ) >= 41 )
		assert_( sizeof( hn1.h1.gf ) = 40 )
		assert_( F( cast( T, 1 ) ) = 47 )
		assert_( FP( cast( T, 1 ) ) = 40 )
		assert_( FF( cast( T, 1 ) ) = 87 )
	end scope
#endmacro

'' ---- nume locale, într-un namespace ----------------------------------------------

namespace U
	sub Loc( )
		type G
			a as byte
		end type
		enum EN
			EN_A = 2
		end enum
		const CC = 3

		VERIFICA_GLOBAL( ubyte )

		'' la apelant numele rămân ale lui, și după instanțieri
		assert_( sizeof( G ) = 1 )
		assert_( EN.EN_A = 2 )
		assert_( CC = 3 )

		'' tipul local e doar argument
		dim h1 as H( of G )
		assert_( sizeof( h1.v ) = 1 )
		assert_( sizeof( h1.gf ) = 40 )
	end sub

	'' într-un SCOPE din procedură
	sub LocScope( )
		scope
			type G
				a as byte
			end type
			const CC = 3
			VERIFICA_GLOBAL( byte )
			assert_( sizeof( G ) + CC = 4 )
		end scope
		assert_( sizeof( G ) = 40 )
	end sub

	'' cerut de un câmp al unui TYPE local
	sub LocField( )
		type G
			a as byte
		end type
		type L
			as H( of ushort ) h1
			as G g1
		end type
		dim q as L
		assert_( sizeof( q.h1.gf ) = 40 )
		assert_( sizeof( q.g1 ) = 1 )
	end sub
end namespace

'' ---- numele sunt ale namespace-ului apelantului ----------------------------------

namespace V
	type G
		a as byte
	end type
	enum EN
		EN_A = 2
	end enum
	const CC = 3

	sub Caller( )
		VERIFICA_GLOBAL( short )
		assert_( sizeof( G ) + CC = 4 )
	end sub

	'' corpul datorat se compilează la următoarea instrucțiune de la nivel de modul,
	'' care e tot în V
	type VT
		as H( of single ) h1
	end type
end namespace

'' ---- într-o metodă, cu nume locale -----------------------------------------------

type M
	z as long
	declare sub Go( )
end type

sub M.Go( )
	type G
		a as byte
	end type
	const CC = 3
	VERIFICA_GLOBAL( long )
	assert_( sizeof( G ) + CC = 4 )
end sub

'' ---- prin USING ------------------------------------------------------------------

namespace X
	type G
		a as byte
	end type
	const CC = 3
	const XA = 11, XB = 12
	type XT
		a( 0 to 4 ) as byte
	end type
end namespace

sub PrinUsing( )
	using X
	dim h1 as H( of longint )
	assert_( sizeof( h1.gf ) = 40 )
	assert_( h1.Mare( ) = 47 )
	assert_( XA = 11 )
	assert_( sizeof( XT ) = 5 )
end sub

'' ---- genericul e în namespace, numele apelantului sunt globale ---------------------

namespace N
	type G2
		a( 0 to 9 ) as long
	end type
	enum EN2
		EN2_A = 5
	end enum
	const CC2 = 7

	type Box( of T )
		g as G2
		c( 0 to CC2-1 ) as byte
		e( 0 to EN2_A-1 ) as byte
		v as T
		declare function Mare( ) as long
	end type

	function Box( of T ).Mare( ) as long
		return sizeof( G2 ) * 100 + CC2 * 10 + EN2_A
	end function

	function Id( of T )( byval x as T ) as T
		dim b as Box( of T )
		assert_( sizeof( b.g ) = 40 )
		assert_( b.Mare( ) = 4075 )
		return x
	end function

	'' un USING dintr-o procedură a lui N nu e al genericului
	namespace Alt
		type G3
			a as byte
		end type
	end namespace
	function CuUsing( ) as long
		using X
		dim b as Box( of string )
		return sizeof( b.g ) + XA
	end function
end namespace

#macro VERIFICA_N( T )
	scope
		dim b as N.Box( of T )
		assert_( sizeof( b.g ) = 40 )
		assert_( ubound( b.c ) = 6 )
		assert_( ubound( b.e ) = 4 )
		assert_( b.Mare( ) = 4075 )
		assert_( N.Id( cast( T, 9 ) ) = 9 )
	end scope
#endmacro

sub LocN( )
	type G2
		a as byte
	end type
	enum EN2
		EN2_A = 2
	end enum
	const CC2 = 3
	VERIFICA_N( byte )
	assert_( sizeof( G2 ) + CC2 + EN2_A = 6 )
end sub

'' variabile cu numele tipurilor, constantelor și parametrilor de tip
sub VarN( )
	dim G2 as long = 1, CC2 as long = 2, EN2_A as long = 3, T as long = 4, v as long = 5
	VERIFICA_N( short )
	assert_( G2 + CC2 + EN2_A + T + v = 15 )
end sub

'' ---- instrucțiunea întreruptă ----------------------------------------------------
''
'' Token-ul de după instanțiere e deja citit când corpul e reluat, cu lanțul lui de
'' simboluri; la un nume importat lanțul e chiar nodul din tabela USING-urilor.

namespace Y
	const YA = 5, YB = 6
	using X
end namespace

sub Intrerupta( )
	using Y
	using N
	dim as string s = N.Id( 1l ) & XA & N.Id( 2 ) & XB & N.Id( 3ll ) & YA & N.Id( cubyte( 4 ) ) & YB & CC2
	assert_( s = "11121235467" )
	dim b1 as N.Box( of X.XT ), b2 as XT, b3 as N.Box( of XT ptr ), b4 as XT
	assert_( sizeof( b2 ) + sizeof( b4 ) = 10 )
	assert_( sizeof( b1.g ) + sizeof( b3.g ) = 80 )
end sub

'' ---- lambda ----------------------------------------------------------------------

function Aplica( of F )( byval fn as F ) as long
	return fn( 1 ) + sizeof( G ) * 1000
end function

namespace W
	const WC = 5

	function Lambde( ) as long
		type G
			a as byte
		end type
		dim k as long = 100

		'' lambda-ul vede tipul local, genericul cerut din corpul lui nu
		var fn = function( byval x as long ) as long
			dim h1 as H( of zstring ptr ), l as G
			return sizeof( h1.gf ) * 100 + sizeof( l ) * 10 + WC
		end function
		assert_( fn( 1 ) = 4015 )
		assert_( Aplica( fn ) = 44015 )

		'' și cu captură, cu alt lambda în corp
		var c = function[ byval k ]( byval x as long ) as long
			dim h1 as H( of any ptr ), l as G
			var i = function( byval y as long ) as long
				dim h2 as H( of string ), l2 as G
				return sizeof( h2.gf ) + sizeof( l2 ) + WC
			end function
			return sizeof( h1.gf ) * 100 + sizeof( l ) * 10 + k * 10000 + i( 1 )
		end function
		assert_( c( 1 ) = 1004056 )
		assert_( Aplica( c ) = 1044056 )
		return 1
	end function

	'' un lambda din alt lambda vede și el namespace-ul; la fel într-un generic
	function InLambda( ) as long
		var fn = function( ) as long
			var g1 = function( ) as long : return WC : end function
			return g1( ) * 10 + WC
		end function
		return fn( )
	end function

	function InGeneric( of T )( byval x as T ) as long
		var fn = function( byval y as T ) as long
			var g1 = function( byval z as T ) as long : return WC * 10 + sizeof( T ) : end function
			return g1( y )
		end function
		return fn( x )
	end function
end namespace

'' numele global nu mai ascunde unul din namespace-ul în care e scris corpul
type Sus
	a as byte
end type
namespace Z
	type Sus
		a( 0 to 9 ) as long
	end type
	function Fz( of T )( byval x as T ) as long
		return sizeof( Sus )
	end function
	function Lz( ) as long
		var fn = function( ) as long : return sizeof( Sus ) : end function
		return fn( )
	end function
end namespace

'' ----

U.Loc( )
U.LocScope( )
U.LocField( )
V.Caller( )
dim vt1 as V.VT
assert_( vt1.h1.Mare( ) = 47 )
dim m1 as M
m1.Go( )
PrinUsing( )
LocN( )
VarN( )
assert_( N.CuUsing( ) = 51 )
Intrerupta( )
assert_( W.Lambde( ) = 1 )
assert_( W.InLambda( ) = 55 )
assert_( W.InGeneric( cshort( 1 ) ) = 52 )
assert_( Z.Fz( 1l ) = 40 )
assert_( Z.Lz( ) = 40 )

'' într-un SCOPE de la nivel de modul
scope
	type G2
		a as byte
	end type
	enum EN2
		EN2_A = 2
	end enum
	const CC2 = 3
	VERIFICA_N( double )
	assert_( sizeof( G2 ) + CC2 + EN2_A = 6 )
end scope
