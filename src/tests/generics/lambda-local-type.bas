' TEST_MODE : COMPILE_AND_RUN_OK

'' Un lambda care folosește un TYPE sau ENUM declarat în procedura lui.
''
'' Corpul lambda-ului se compilează la nivel de modul, după sfârșitul procedurii,
'' când numele local nu mai exista: error 59 la parametru și error 14 în corp, deși
'' antetul, compilat pe loc, trecea.  Acum corpul vede tipurile locale care erau
'' vizibile acolo unde e scris lambda-ul, și doar el.

#include once "fb/array.bi"

#define assert_(e) if (e) = 0 then fb_Assert(__FILE__, __LINE__, __FUNCTION__, #e)

dim shared as long res

'' ---- genericele ------------------------------------------------------------

function Aplica( of T, F )( byref v as T, byval fn as F ) as long
	return fn( v )
end function

function Schimba( of T )( byref v as T, byval fn as function( byref x as T ) as T ) as T
	return fn( v )
end function

type Box( of T )
	as T v
	declare function Map( byval fn as function( byref x as T ) as long ) as long
end type

function Box( of T ).Map( byval fn as function( byref x as T ) as long ) as long
	return fn( this.v )
end function

'' ---- semnătură și corp --------------------------------------------------------

sub TestBasic( )
	type L
		a as long
		b as long
	end type
	dim q as L
	q.a = 5

	dim f as function( byref x as L ) as long = _
		function( byref x as L ) as long
			dim y as L = x
			dim p as L ptr = @y
			return p->a + sizeof( L )
		end function
	assert_( f( q ) = 13 )

	'' pe o linie, cu parametrul numit ca tipul (l și L sunt același nume)
	dim g as function( byref l as L ) as long = _
		function( byref l as L ) as long : dim as L m = l : return l.a + m.a : end function
	assert_( g( q ) = 10 )

	'' rezultat de tip local, și tipul doar în corp
	dim h as function( byval n as long ) as L = _
		function( byval n as long ) as L
			dim as L r
			r.a = n
			r.b = n * 2
			return r
		end function
	assert_( h( 4 ).b = 8 )

	dim s as function( ) as long = function( ) as long : return sizeof( L ) : end function
	assert_( s( ) = 8 )

	'' pointer la procedură cu tipul local în semnătura lui
	dim k as function( byval fn as function( byref x as L ) as long, byref x as L ) as long = _
		function( byval fn as function( byref x as L ) as long, byref x as L ) as long
			return fn( x ) + 1
		end function
	assert_( k( f, q ) = 14 )
end sub

'' ---- argument pentru un generic --------------------------------------------------

sub TestGenericArg( )
	type L
		a as long
	end type
	dim q as L
	q.a = 7
	assert_( Aplica( q, function( byref x as L ) as long : return x.a * 2 : end function ) = 14 )
	res = Schimba( q, function( byref x as L ) as L
			dim r as L
			r.a = x.a + 1
			return r
		end function ).a
	assert_( res = 8 )
	assert_( Schimba( of L )( q, function( byref x as L ) as L : return x : end function ).a = 7 )

	'' două în aceeași instrucțiune
	assert_( Aplica( q, function( byref x as L ) as long : return x.a : end function ) + _
	         Aplica( q, function( byref x as L ) as long : return sizeof( L ) : end function ) = 11 )

	dim b as Box( of L )
	b.v = q
	assert_( b.Map( function( byref x as L ) as long : return x.a - 1 : end function ) = 6 )

	'' tipul local ca argument de tip, în corpul lambda-ului
	res = Aplica( b, function( byref x as Box( of L ) ) as long
			dim c as Box( of L ) = x
			dim v as FB.Array( of L )
			v.Push( c.v )
			v.Push( x.v )
			return v[ 1 ].a * 10 + v.Count( )
		end function )
	assert_( res = 72 )
end sub

'' același nume, altă procedură: alt tip
sub TestSameName( )
	type L
		z( 0 to 2 ) as long
		a as long
	end type
	dim q as L
	q.a = 3
	assert_( Aplica( q, function( byref x as L ) as long : return x.a + sizeof( L ) : end function ) = 19 )
end sub

'' ---- ENUM, alias de tip -------------------------------------------------------------

sub TestEnum( )
	enum E
		e1 = 1
		e2 = 7
	end enum
	enum X explicit
		one = 11
	end enum
	dim v as E = e2
	res = Aplica( v, function( byref x as E ) as long
			if( x = e2 ) then return e1 + E.e2
			return 0
		end function )
	assert_( res = 8 )
	assert_( Schimba( v, function( byref x as E ) as E : return e1 : end function ) = e1 )
	dim f as function( ) as X = function( ) as X : return X.one : end function
	assert_( f( ) = X.one )
end sub

sub TestAlias( )
	type L
		a as long
	end type
	type LP as L ptr
	type Num as short
	type Nume as zstring * 8
	type Fn as function( byref x as L ) as long
	dim q as L
	q.a = 6
	dim p as LP = @q
	assert_( Aplica( p, function( byref x as LP ) as long : return x->a + sizeof( Num ) : end function ) = 8 )
	dim z as function( ) as long = function( ) as long
			dim s as Nume = "abc"
			return sizeof( Nume ) * 10 + sizeof( s ) + len( s )
		end function
	assert_( z( ) = 91 )
	dim f as Fn = function( byref x as L ) as long : return x.a : end function
	res = Aplica( f, function( byref g as Fn ) as long
			dim y as L
			y.a = 9
			return g( y )
		end function )
	assert_( res = 9 )

	'' folosit înainte de a fi declarat
	type FwdM as M
	type N
		m as FwdM ptr
	end type
	type M
		z as long
	end type
	dim m0 as M
	m0.z = 12
	dim n0 as N
	n0.m = @m0
	res = Aplica( n0, function( byref x as N ) as long
			dim as FwdM ptr mp = x.m
			return mp->z
		end function )
	assert_( res = 12 )
end sub

'' ---- scope-uri: se vede tipul din locul în care e scris lambda-ul ----------------------

sub TestScopes( )
	type K
		k as byte
	end type
	dim as function( ) as long s1, s2
	scope
		type L
			a( 0 to 3 ) as long
		end type
		s1 = function( ) as long : return sizeof( L ) * 10 + sizeof( K ) : end function
	end scope
	scope
		type L
			a as long
		end type
		s2 = function( ) as long : return sizeof( L ) * 10 + sizeof( K ) : end function
	end scope
	assert_( s1( ) = 161 )
	assert_( s2( ) = 41 )
end sub

'' ---- un tip global cu același nume -------------------------------------------------------

type G
	a( 0 to 9 ) as long
end type

function SizeOfG( of T )( byval x as T ) as long
	return sizeof( G ) + x
end function

type HasG( of T )
	as G g
	as T v
end type

namespace Umbra
sub TestGlobalSameName( )
	dim before as function( ) as long = function( ) as long : return sizeof( G ) : end function
	type G
		a as short
	end type
	'' genericele folosite întâi din corpul lambda-ului văd tipul global, iar după ele
	'' parametrul 'g' și tipul local sunt din nou cele de dinainte
	dim f as function( byref g as G ) as long = function( byref g as G ) as long
			dim as long r = SizeOfG( culng( 2 ) )
			dim h as HasG( of ubyte )
			r += sizeof( h.g ) * 100
			dim y as G = g
			return r + y.a * 10000 + sizeof( y ) * 100000
		end function
	dim q as G
	q.a = 3
	assert_( f( q ) = 234042 )
	assert_( before( ) = 40 )
end sub
end namespace

'' după procedură, numele e iar al tipului global
dim shared as function( ) as long after_ = function( ) as long : return sizeof( G ) : end function

'' ---- lambda în lambda ------------------------------------------------------------------------

sub TestNested( )
	type L
		a as long
	end type
	enum E
		e5 = 5
	end enum
	dim q as L
	q.a = 2
	res = Aplica( q, function( byref x as L ) as long
			type M
				l as L
				b as long
			end type
			dim m0 as M
			m0.l = x
			m0.b = e5
			dim as long r = Aplica( m0, function( byref y as M ) as long
					dim z as L = y.l
					return z.a * y.b + e5
				end function )
			'' corpul își poate declara propriul L, care îl ascunde pe cel din afară
			dim t as function( ) as long = function( ) as long
					dim l as long = 1
					type L
						a( 0 to 1 ) as long
					end type
					dim s as function( ) as long = function( ) as long : return sizeof( L ) : end function
					return s( ) * l
				end function
			r += t( ) * 100
			return r + sizeof( L ) * 1000
		end function )
	assert_( res = 4815 )
end sub

'' ---- capturi -------------------------------------------------------------------------------------

sub TestCapture( )
	type L
		a as long
	end type
	enum E
		e3 = 3
	end enum
	dim q as L, total as long, base_ as L
	q.a = 4
	base_.a = 100

	var f = function[ byval base_, byref total ]( byref x as L ) as long
			dim y as L = x
			total += y.a + e3
			return base_.a + y.a + sizeof( L )
		end function
	assert_( f( q ) = 108 )
	assert_( total = 7 )
	assert_( Aplica( q, f ) = 108 )
	assert_( total = 14 )

	'' tipul doar în corp, și un lambda în corpul celui cu capturi
	var g = function[ byval base_ ]( byval n as long ) as L
			dim r as L
			r.a = Aplica( base_, function( byref x as L ) as long : return x.a + sizeof( L ) : end function ) + n
			return r
		end function
	assert_( g( 1 ).a = 105 )

	'' lambda cu capturi în corpul unuia fără
	res = Aplica( q, function( byref x as L ) as long
			dim k as L
			k.a = 20
			var h = function[ byref k ]( byref z as L ) as long
					dim w as L = z
					return k.a + w.a + e3
				end function
			return h( x )
		end function )
	assert_( res = 27 )
end sub

'' ---- procedura e în namespace, metodă, privată, generică -------------------------------------------

namespace N
	const C as long = 1000
	type Glob
		a as long
	end type

	private function Priv( ) as long
		type L
			a as long
			g as Glob
		end type
		dim q as L
		q.a = 1
		dim b as Box( of L )
		b.v = q
		return b.Map( function( byref x as L ) as long
				dim bb as Box( of L )
				bb.v = x
				return bb.v.a + sizeof( L ) + sizeof( Glob ) + C
			end function )
	end function

	function Pub( ) as long
		return Priv( )
	end function
end namespace

type Cls
	as long k
	declare function Met( ) as long
	declare static function Stat( ) as long
end type

function Cls.Met( ) as long
	type L
		a as long
	end type
	dim q as L
	q.a = this.k
	return Aplica( q, function( byref x as L ) as long : dim y as L = x : return y.a + 1 : end function )
end function

static function Cls.Stat( ) as long
	enum E
		e8 = 8
	end enum
	var f = function( byval x as E ) as long : return x + e8 : end function
	return f( e8 )
end function

function InGeneric( of T )( byval x as T ) as long
	type Pr
		a as T
		b as T
	end type
	dim p as Pr
	p.b = x
	dim k as long = 1
	var f = function[ byval k ]( byref z as Pr ) as long
			dim w as Pr = z
			return w.b + k
		end function
	return Aplica( p, function( byref z as Pr ) as long
			dim w as Pr = z
			dim t2 as T = w.b
			return t2 * 100 + sizeof( Pr )
		end function ) + f( p )
end function

TestBasic( )
TestGenericArg( )
TestGenericArg( )
TestSameName( )
TestEnum( )
TestAlias( )
TestScopes( )
Umbra.TestGlobalSameName( )
assert_( after_( ) = 40 )
TestNested( )
TestCapture( )
assert_( N.Pub( ) = 1013 )
dim c as Cls
c.k = 41
assert_( c.Met( ) = 42 )
assert_( Cls.Stat( ) = 16 )
assert_( InGeneric( cshort( 3 ) ) = 308 )
assert_( InGeneric( 2.0 ) = 219 )

'' ---- într-un SCOPE de la nivel de modul ----------------------------------------------------------------

scope
	type L
		a as long
		b as long
	end type
	dim q as L
	q.a = 1
	assert_( Aplica( q, function( byref x as L ) as long : return x.a + sizeof( L ) : end function ) = 9 )
	var f = function[ byval q ]( ) as long : dim y as L = q : return y.a + sizeof( L ) : end function
	assert_( f( ) = 9 )
end scope
