'' Erori într-un lambda care folosește tipuri declarate în procedura lui: corpul le
'' vede pe cele vizibile acolo unde e scris, deci erorile sunt doar cele reale, la
'' linia lor.  Înainte, primul mesaj era error 59 la parametrul de tip local.
''
'' See readme.txt: this file is compiled for five targets and the output is
'' diffed against the checked-in goldens under r/.

function Aplica( of T, F )( byref v as T, byval fn as F ) as long
	return fn( v )
end function

#print === camp lipsa, pe a doua linie a corpului ===
sub Test1( )
	type L
		a as long
	end type
	dim q as L
	print Aplica( q, function( byref x as L ) as long
			dim y as L = x
			return y.a + y.lipsa
		end function )
end sub

#print === tipul altei proceduri si un tip declarat dupa lambda ===
sub Test2( )
	dim f as function( ) as long = function( ) as long
			dim y as L
			return 1
		end function
	dim g as function( ) as long = function( ) as long
			dim y as Tarziu
			return 1
		end function
	type Tarziu
		a as long
	end type
end sub

#print === tipul unui SCOPE inchis ===
sub Test3( )
	scope
		type S
			a as long
		end type
	end scope
	dim f as function( ) as long = function( ) as long
			dim y as S
			return 1
		end function
end sub

#print === variabila locala ramane necapturata ===
sub Test4( )
	type L
		a as long
	end type
	dim q as L
	dim f as function( ) as long = function( ) as long : return q.a : end function
end sub

#print === gata ===
