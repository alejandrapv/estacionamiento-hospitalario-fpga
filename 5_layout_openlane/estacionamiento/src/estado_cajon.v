// ============================================================================
// estado_cajon.v
// Máquina de estados de UN cajón de estacionamiento.
//
//   DISPONIBLE  (verde)               : libre, nadie lo apartó.
//   RESERVADO   (amarillo)            : alguien lo apartó desde la app; corre el
//                                       temporizador de 30 s.
//   VERIFICANDO (amarillo parpadeando): llegó un auto a un lugar apartado y el
//                                       sistema espera que se identifique
//                                       (tag RFID o botón "Ya llegué" de la app).
//   OCUPADO     (rojo)                : hay un auto autorizado.
//   ALERTA      (rojo parpadeando +   : el auto que llegó NO es el que apartó
//                buzzer)                (o no se identificó a tiempo). Se avisa
//                                       a seguridad.
//
// Cajón exclusivo de ambulancias (EXCLUSIVO_AMBULANCIA = 1):
//   - No se puede apartar desde la app.
//   - Se comporta como si estuviera "apartado para siempre" a ID_AMBULANCIA:
//     si se estaciona algo que no sea una ambulancia -> ALERTA.
//   - Su LED de disponible es AZUL.
//
// Prioridad de ambulancias: si una ambulancia (ID_AMBULANCIA) se identifica en
// un cajón apartado por otra persona, se le permite estacionarse (OCUPADO).
// ============================================================================
module estado_cajon #(
    parameter       EXCLUSIVO_AMBULANCIA = 0,
    parameter [7:0] ID_AMBULANCIA        = 8'hFF,
    parameter       SEG_VERIFICACION     = 10     // segundos para identificarse (máx. 31)
)(
    input  wire       clk,
    input  wire       reset,
    input  wire       tick_1s,
    input  wire       presente,        // sensor del cajón (ya filtrado)
    input  wire       reservar,        // pulso: reserva aprobada por control_reservas
    input  wire [7:0] id_nuevo,        // ID del usuario que aparta
    input  wire       cancelar,        // pulso: cancelación aprobada
    input  wire       tiempo_agotado,  // del temporizador_30s
    input  wire       acceso_ok,       // pulso del verificador: el auto coincide
    input  wire       acceso_mal,      // pulso del verificador: el auto NO coincide
    input  wire [7:0] id_detectado,    // ID que se leyó en el cajón
    input  wire       atender,         // pulso: seguridad atendió la alerta
    output reg  [2:0] estado,
    output reg  [7:0] id_reserva,      // ID del titular (00 = nadie)
    output reg  [7:0] id_intruso       // ID del auto no autorizado (00 = no identificado)
);

    localparam DISPONIBLE  = 3'd0;
    localparam RESERVADO   = 3'd1;
    localparam VERIFICANDO = 3'd2;
    localparam OCUPADO     = 3'd3;
    localparam ALERTA      = 3'd4;

    // ID que queda guardado cuando el cajón está libre
    localparam [7:0] ID_LIBRE = EXCLUSIVO_AMBULANCIA ? ID_AMBULANCIA : 8'h00;

    reg [4:0] seg_verif;   // segundos transcurridos en VERIFICANDO

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            estado     <= DISPONIBLE;
            id_reserva <= ID_LIBRE;
            id_intruso <= 8'h00;
            seg_verif  <= 5'd0;
        end
        else begin
            case (estado)

                // ------------------------------------------------------------
                DISPONIBLE: begin
                    if (presente) begin
                        if (EXCLUSIVO_AMBULANCIA) begin
                            // Cajón de ambulancia: hay que comprobar quién es
                            estado    <= VERIFICANDO;
                            seg_verif <= 5'd0;
                        end
                        else begin
                            // Lugar libre sin reserva: cualquiera puede usarlo
                            estado     <= OCUPADO;
                            id_reserva <= 8'h00;
                        end
                    end
                    else if (reservar && !EXCLUSIVO_AMBULANCIA) begin
                        estado     <= RESERVADO;
                        id_reserva <= id_nuevo;
                    end
                end

                // ------------------------------------------------------------
                RESERVADO: begin
                    if (presente) begin
                        // Llegó un auto: ¿es el que apartó?
                        estado    <= VERIFICANDO;
                        seg_verif <= 5'd0;
                    end
                    else if (cancelar || tiempo_agotado) begin
                        // Se canceló o pasaron los 30 s: se libera
                        estado     <= DISPONIBLE;
                        id_reserva <= ID_LIBRE;
                    end
                end

                // ------------------------------------------------------------
                VERIFICANDO: begin
                    if (!presente) begin
                        // El auto se fue antes de identificarse
                        if (EXCLUSIVO_AMBULANCIA)
                            estado <= DISPONIBLE;
                        else
                            estado <= RESERVADO;   // la reserva sigue (el tiempo estaba en pausa)
                    end
                    else if (acceso_ok) begin
                        estado <= OCUPADO;
                        if (id_detectado == ID_AMBULANCIA)
                            id_reserva <= ID_AMBULANCIA;   // la ambulancia tomó el lugar
                    end
                    else if (acceso_mal) begin
                        estado     <= ALERTA;              // auto identificado pero distinto
                        id_intruso <= id_detectado;
                    end
                    else if (tick_1s) begin
                        if (seg_verif >= SEG_VERIFICACION - 1) begin
                            estado     <= ALERTA;          // nadie se identificó a tiempo
                            id_intruso <= 8'h00;
                        end
                        else
                            seg_verif <= seg_verif + 1'b1;
                    end
                end

                // ------------------------------------------------------------
                OCUPADO: begin
                    if (!presente) begin
                        estado     <= DISPONIBLE;
                        id_reserva <= ID_LIBRE;
                    end
                end

                // ------------------------------------------------------------
                ALERTA: begin
                    if (!presente) begin
                        estado     <= DISPONIBLE;
                        id_reserva <= ID_LIBRE;
                        id_intruso <= 8'h00;
                    end
                    else if (atender) begin
                        // Seguridad ya atendió (sanción aplicada): queda ocupado
                        // por el auto infractor
                        estado     <= OCUPADO;
                        id_reserva <= id_intruso;
                    end
                end

                default: estado <= DISPONIBLE;
            endcase
        end
    end

endmodule
