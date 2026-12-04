// ============================================================================
// control_reservas.v
// Decide si una solicitud de la app se acepta o se rechaza.
//
// Apartar (R): se acepta solo si
//   - el número de cajón existe,
//   - el ID de usuario es válido (no 00 ni el de ambulancia),
//   - el cajón NO es exclusivo de ambulancias,
//   - el cajón está DISPONIBLE,
//   - ese usuario no tiene ya otro lugar apartado (1 reserva por usuario).
// Cancelar (C): solo el titular puede cancelar, y solo si sigue APARTADO.
//
// Motivos de rechazo (ASCII, se mandan a la app):
//   'I' = cajón o ID inválido        'B' = cajón exclusivo de ambulancias
//   'O' = el cajón no está libre     'U' = el usuario ya tiene otra reserva
//   'C' = no se puede cancelar (no es el titular o ya no está apartado)
// ============================================================================
module control_reservas #(
    parameter           N                  = 4,
    parameter [N-1:0]   MASCARA_AMBULANCIA = 4'b1000,
    parameter [7:0]     ID_AMBULANCIA      = 8'hFF
)(
    input  wire           clk,
    input  wire           reset,
    input  wire           solicitud,        // pulso
    input  wire           es_cancelacion,   // 0 = apartar, 1 = cancelar
    input  wire [2:0]     cajon,            // 0 .. N-1
    input  wire [7:0]     id_usuario,
    input  wire [3*N-1:0] estados,
    input  wire [8*N-1:0] ids_reserva,
    output reg  [N-1:0]   reservar,         // pulsos (uno por cajón)
    output reg  [N-1:0]   cancelar,         // pulsos (uno por cajón)
    output reg  [7:0]     id_aprobado,      // ID que acompaña al pulso
    output reg            rechazo,          // pulso
    output reg  [2:0]     rechazo_cajon,
    output reg  [7:0]     rechazo_motivo
);

    localparam DISPONIBLE  = 3'd0;
    localparam RESERVADO   = 3'd1;
    localparam VERIFICANDO = 3'd2;

    // ---- Información del cajón solicitado y del usuario ----
    reg [2:0] estado_sel;
    reg [7:0] id_sel;
    reg       es_ambulancia;
    reg       usuario_con_reserva;
    integer   j;

    always @(*) begin
        estado_sel          = 3'd0;
        id_sel              = 8'h00;
        es_ambulancia       = 1'b0;
        usuario_con_reserva = 1'b0;
        for (j = 0; j < N; j = j + 1) begin
            if (cajon == j) begin
                estado_sel    = estados[3*j +: 3];
                id_sel        = ids_reserva[8*j +: 8];
                es_ambulancia = MASCARA_AMBULANCIA[j];
            end
            if (((estados[3*j +: 3] == RESERVADO) || (estados[3*j +: 3] == VERIFICANDO)) &&
                (ids_reserva[8*j +: 8] == id_usuario))
                usuario_con_reserva = 1'b1;
        end
    end

    // ---- Decisión ----
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            reservar       <= {N{1'b0}};
            cancelar       <= {N{1'b0}};
            id_aprobado    <= 8'h00;
            rechazo        <= 1'b0;
            rechazo_cajon  <= 3'd0;
            rechazo_motivo <= 8'h00;
        end
        else begin
            reservar <= {N{1'b0}};
            cancelar <= {N{1'b0}};
            rechazo  <= 1'b0;

            if (solicitud) begin
                id_aprobado   <= id_usuario;
                rechazo_cajon <= cajon;

                if ((cajon >= N) || (id_usuario == 8'h00) || (id_usuario == ID_AMBULANCIA)) begin
                    rechazo        <= 1'b1;
                    rechazo_motivo <= "I";
                end
                else if (es_cancelacion) begin
                    if ((estado_sel == RESERVADO) && (id_sel == id_usuario))
                        cancelar[cajon] <= 1'b1;
                    else begin
                        rechazo        <= 1'b1;
                        rechazo_motivo <= "C";
                    end
                end
                else if (es_ambulancia) begin
                    rechazo        <= 1'b1;
                    rechazo_motivo <= "B";
                end
                else if (estado_sel != DISPONIBLE) begin
                    rechazo        <= 1'b1;
                    rechazo_motivo <= "O";
                end
                else if (usuario_con_reserva) begin
                    rechazo        <= 1'b1;
                    rechazo_motivo <= "U";
                end
                else begin
                    reservar[cajon] <= 1'b1;
                end
            end
        end
    end

endmodule
