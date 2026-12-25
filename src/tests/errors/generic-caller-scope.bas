'' Un nume care există doar la apelant nu se vede din corpul unui generic.
''
'' LOC e local in P, dar corpul lui Doar e scris la nivel de modul, unde nu există
'' niciun LOC.  Înainte se compila, cu tipul procedurii care il cerea prima dată.

type Doar( of T )
	as T v
	as LOC l
end type

namespace U
	sub P( )
		type LOC
			a as byte
		end type
		dim x as Doar( of long )
	end sub
end namespace
