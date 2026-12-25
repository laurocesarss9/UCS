# F4.6 — rascunho de desenho (nada disto está no projeto ainda; não foi contado a quem joga)

Ordem: F4.6a motos → F4.6b garagem → F4.6c economia → F4.6d atividades → F4.7 fechar 0.4.0.

## F4.6a Motos
Modelos (data/vehicles/modelos.json, "form": {"moto": {...}} como o "tall" do ônibus):
- `moto_trail` "Siriema 300": policial (sirene, bauleto, adesivo). Entre-eixos 1,42; roda r .32; banco .86.
- `moto` "Maritaca 160": civil, a mais comum na rua; motoboy com bauleto/bag.
- `lambreta` "Siri 125": rodas r .25, assoalho, escudo na frente (depois das outras duas).

Malha: `src/vehicles/body/moto_body.gd` com a mesma "cara" do CarBody (shell, form.wheel_r/wheel_w, hubs(), dims(), hinges() = {},
collision_hulls()). HERO: garfo + guidão + roda da frente num pivô que gira no eixo de direção (Part novo ou nó próprio).
Frota: Moves novo (6 = FORK) no sombreador: gira em volta do eixo inclinado; rodas em x = 0 (turn_wheel usa sign(x)*half_track → half_track 0).
Inclinação da frota: a transformação da instância já leva o giro (basis com roll): Traffic escreve a inclinação no xf do desenho.
Gente: CarPeople.Figure com pose de moto e capacete; UV.x = 0 (quem dirige). De perto (HERO) mais segmentos.

Física (Vehicle): is_moto() = form.has("moto"). 4 WheelSim (2 por roda, x ±.07) para não mexer em quem usa wheels[0..3].
LEAN 1 (força do pneu na altura do centro de massa) + mola de pé (torque só no eixo do comprimento, alvo = vertical do mundo).
Inclinação só no visual: `lean` = atan(v·giro/g), até 42°, amortecida; parada sem ninguém: descanso lateral (−11°).
`seat_xf(i)` = lugar do banco já inclinado (Seating usa isto em vez de seat(i)); limbs_of: mãos no guidão, pés nas pedaleiras;
abaixo de 1,2 m/s o pé esquerdo no chão.
Queda: batida > 5,5 m/s joga Ventura no chão (Driving.fall): dano, "stunned", moto deitada de verdade (física solta, sem mola);
levantar = segurar E ao lado dela. _rescue não levanta moto sozinha (a não ser água/vazio).
Motor: Drivetrain igual, com som mais agudo (rate); câmera mais perto, com 35% da inclinação.
Capacete: HumanoidRig.set_helmet(on, cor): casco no osso da cabeça, cabelo escondido; põe ao subir, tira ao descer.

Quem está à volta:
- Parceiro: Pacheco não sobe (joelho): "Eu fico na rádio." Volta para a base/VTR; Partner.board(car) com is_moto → leave(stay).
- Detido: has_rear() falso → viatura de apoio busca (já existe).
- Parar motociclista: encosta igual; conversa cara a cara, tira o capacete; sem porta/vidro (door_of −1).
- Trânsito: _pick_kind com peso por hora; corredor (passar entre carros parados) numa segunda leva.
- Motociclista atingido: cai, sentado no chão, socorro (mesmo caminho de atropelamento). Ninguém morre.
- Pontos do código que supõem portas: traffic_stop 387/440/550, driving 88/98/174, partner 487/495/543, custody_ride, call_crash 227,
  partner_post 98/110, vehicle_visual.sill_of/door_of, seating (porta de trás), car_steps.

## F4.6b Garagem
"Quadro de chaves" na base (e na base do porto): tela com os veículos por patente (Cerrado 4x4 desde o começo; moto com Cabo;
outros depois), avaria, gasolina fora. O escolhido vai para a vaga. Reaproveita viatura_base_1..5 e viatura_porto_1..3.

## F4.6c Economia
GameState.money (campo novo no salvamento, 0 em jogo antigo): soldo por serviço (nunca bônus por prisão), por patente.
Comprar nos balcões das 105 lojas: comida (vida/fôlego), curativo na farmácia; barbeiro/roupa; melhoria de bairro (quadra, luz, muro).

## F4.6d Atividades
Dados em data/atividades/*.json + um motor: corrida com pontos (a pé, moto, carro), altinha, pesca no cais, porrinha no botequim,
fotos de cartão-postal. Recompensa: dinheiro pequeno, reputação, páginas do caderno.

---
## Situação do protótipo (em este ramo, 05:37 UTC de 25/12)

Pronto e fotografado (pranchas em (oficina)/motos/*.png): `soft_mesh.gd`, `moto_body.gd`, `moto_wheel.gd`, dois modelos
(`moto_policia` "Siriema 300" e `moto` "Maritaca 160"; dados em `(oficina)/moto_dados.py`, que escreve em modelos.json),
adesivo `adesivo_moto_policia` (tools/vehicles/gen_liveries.py), `VehicleCatalog.is_moto/_sculpt_moto`, sombreador
(`fork`, Moves.FORK e STAND), piloto de capacete na malha da frota (`CarPeople.rider`), `Motorist.helmet`.
Foto: `bash (oficina)/moto_foto.sh <pasta> <modelo> <nível 0-3> "frente34,lado,tras34,painel,frente,tras,motor,roda,cima"`
(env LUZES, ESTERCO). Levar para o projeto = copiar esses arquivos e o trecho dos dados.

## O que falta de código (decisões)

- `Motorcycle extends Vehicle`: 4 WheelSim (x ±.07); `_rise` (hoje const LEAN) vira variável: 1.0 na moto; torque de
  rolagem para ficar em pé; `lean` = atan(v·giro/g) até 42°, só no visual e no assento.
- `Vehicle.tilt() -> Transform3D` (identidade nos carros): Seating.step usa `car.global_transform * car.tilt() * place`.
- `Vehicle.seat_pose(i)` ("drive"/"ride"; moto "pilot"/"pillion") e `Vehicle.sound_door(open)` (moto: descanso).
- `limbs_of`: mãos nos punhos (giram com o garfo), pés nas pedaleiras; devagar, pé esquerdo no chão.
- Montar: pelo lado esquerdo; o pé direito passa por cima da traseira (alvos de LimbReach durante `_k`).
- Capacete fechado: esconde a cabeça e mostra o capacete preso ao osso da cabeça (sem furar cabelo ou boné).
- Queda: batida > 5,5 m/s derruba (Ventura "stunned" 1,5 s, dano; a moto deita de verdade: o corpo recebe a
  inclinação e perde o torque); "Levantar a moto" com E; `_rescue` não a levanta sozinho, salvo água/vazio.
- `headroom` = INF; `has_rear()` = false (detido vai com o apoio); Pacheco não sobe ("Eu fico na rádio").
- Trânsito: moto no `mix` por hora, piloto na malha, inclina na curva; corredor numa segunda etapa.
