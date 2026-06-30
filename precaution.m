clear; clc;
yalmip('clear');

%% ================== 网络参数 ==================
% T=288;
T = 194;
dt_h = 0.25;          % 15min
Np_set = 16;          % MPC预测窗口：4小时 = 16个15min点

root = 25;            % 根节点
nb = 28;              % 节点数

line = [ ...
    1  2;
    2  3;
    3  4;
    4  5;
    5  6;
    6  7;
    7  8;
    8  9;
    3 10;
   10 11;
   11 12;
   12 13;
   13 14;
   14 15;
    6 16;    
   16 17;
   17 18;
   18 19;
   19 20;
   12 20;
   2  21;
   21 22;
   22 23;
   23 24;
   24 25;
   18 26;
   26 27;
   27 28];

nl = size(line,1);    % 支路数=28

% 来线/去线
upstream = zeros(nb,nl);
dnstream = zeros(nb,nl);

for ell = 1:nl
    f = line(ell,1);
    t = line(ell,2);
    dnstream(f,ell) = 1;
    upstream(t,ell) = 1;
end

% 网络参数
r_ab = 0.01 * ones(nl,1);    % 支路电阻
x_ab = 0.01 * ones(nl,1);    % 支路电抗

P_ab_max = 600 * ones(nl,T); % 支路有功限值
Q_ab_max = 600 * ones(nl,T); % 支路无功限值

% 电源所在节点
PV_nodes   = [21 26];    % 光伏所在节点
WT_nodes   = [1 15];     % 风机所在节点
DG_nodes   = [20 25];    % 柴油机所在节点
BESS_nodes = [9 28];     % 储能所在节点
H_nodes    = [15 22];    % 氢能所在节点
EB_nodes   = 19;         % 电锅炉所在节点

non_PV_nodes   = setdiff(1:nb, PV_nodes);
non_WT_nodes   = setdiff(1:nb, WT_nodes);
non_DG_nodes   = setdiff(1:nb, DG_nodes);
non_BESS_nodes = setdiff(1:nb, BESS_nodes);
non_H_nodes    = setdiff(1:nb, H_nodes);
non_EB_nodes   = setdiff(1:nb, EB_nodes);

V0 = 380;          % 电压基准
Vmin = 0 * 380;    % 电压下限
Vmax = 5 * 380;    % 电压上限

%% ================== 风光/负荷参数 ==================
totalLoad_kW = readmatrix('D:\极地程序\数据pre.xlsx', 'Sheet', '基础数据实测', 'Range', 'E194:E387')';

load_weight = readmatrix('D:\极地程序\数据pre.xlsx', 'Sheet', '基础数据实测', 'Range', 'H2:H29')';

load_weight = load_weight(:);      % 28 × 1
totalLoad_kW = totalLoad_kW(:)';    % 1 × 194

Pd_kW = (load_weight / sum(load_weight)) * totalLoad_kW;   % 28 × 194

WT_pre_kW1 = readmatrix('D:\极地微电网\202502-202602_every15.xlsx', 'Sheet', 'sheet1', 'Range', 'D25916:D26109')';
PV_pre_kW1 = readmatrix('D:\极地微电网\202502-202602_every15.xlsx', 'Sheet', 'sheet1', 'Range', 'E25916:E26109')';

WT_pre_kW = [WT_pre_kW1/2; WT_pre_kW1/2];
PV_pre_kW = [PV_pre_kW1/2; PV_pre_kW1/2];

%% ================== 柴发参数 ==================
DG_Pmax_kW = 60;
DG_Pmin_kW = 0;

%% ================== 储能参数 ==================
BESS_Pch_max_kW = 80;
BESS_Pdis_max_kW = 80;

BESS_Emax_kWh = 150;
BESS_Emin_kWh = 20;

BESS_E0_kWh = [85.1730907785542, 53.3855242356656]';
% BESS_E0_kWh=[98.0817014568420,20]';

eta_ch = 0.90;
eta_dis = 0.90;

%% ================== 氢系统参数 ==================
Pel_max_kW = 30;
Pfc_max_kW = 30;

Hmax_kWh = 1200;
Hmin_kWh = 50;

H0_kWh = [50, 50]';

eta_el = 0.70;
eta_fc = 0.65;

%% ================== 储能目标与惩罚参数 ==================
penalty_bess_drop  = 500;    % 电储能下降惩罚系数
penalty_h2_drop    = 500;    % 氢储能下降惩罚系数
penalty_bess_final = 2000;   % 电储终端容量不足惩罚
penalty_h2_final   = 2500;   % 氢储终端容量不足惩罚

E_target_final = [140; 140];     % 两个电储希望达到的容量
H_target_final = [350; 350];     % 两个氢储希望达到的容量

%% ================== 热模型参数 ==================
Tout_C = readmatrix('D:\极地程序\数据pre.xlsx', 'Sheet', '基础数据实测', 'Range', 'K194:K387')';

Tin0_C = 22;
Tmin_C = 20;
Tmax_C = 26;

EB_Pmax_kW = 120;

eta_EB = 0.95;
eta_DG = 0.45;

a_T = 0.96;
b_T = 0.02;

%% ================== MPC结果存储 ==================
P_ab_act = zeros(nl,T);
Q_ab_act = zeros(nl,T);
V_n_act  = zeros(nb,T);
P_n_act  = zeros(nb,T);
Q_n_act  = zeros(nb,T);

P_wt_act = zeros(nb,T);
P_pv_act = zeros(nb,T);

P_dg_act = zeros(nb,T);
Q_dg_act = zeros(nb,T);

P_ch_act  = zeros(nb,T);
P_dis_act = zeros(nb,T);
E_bess_act = zeros(nb,T+1);

Pel_act = zeros(nb,T);
Pfc_act = zeros(nb,T);
H_act = zeros(nb,T+1);

P_EB_act = zeros(nb,T);
Tin_act = zeros(1,T+1);

bess_drop_act = zeros(length(BESS_nodes),T);
h2_drop_act = zeros(length(H_nodes),T);

Obj_act = zeros(1,T);
solve_flag = zeros(1,T);

%% ================== 初始状态 ==================
E_bess_now = zeros(nb,1);
E_bess_now(BESS_nodes) = BESS_E0_kWh;

H_now = zeros(nb,1);
H_now(H_nodes) = H0_kWh;

Tin_now = Tin0_C;

E_bess_act(:,1) = E_bess_now;
H_act(:,1) = H_now;
Tin_act(1) = Tin_now;

%% ================== 求解器设置 ==================
opt = sdpsettings('solver', 'gurobi', ...
    'verbose', 0, ...
    'gurobi.DualReductions', 0, ...
    'gurobi.TuneTimeLimit', 0, ...
    'debug', 1);

%% ================== MPC滚动优化 ==================
for k = 1:T

    fprintf('MPC滚动优化：第 %d / %d 个15min时段\n', k, T);

    % 当前预测窗口长度
    Np = min(Np_set, T-k+1);
    idx = k:k+Np-1;

    % 当前预测窗口数据
    Pd_win = Pd_kW(:,idx);
    WT_pre_win = WT_pre_kW(:,idx);
    PV_pre_win = PV_pre_kW(:,idx);
    Tout_win = Tout_C(idx);

    P_ab_max_win = P_ab_max(:,idx);
    Q_ab_max_win = Q_ab_max(:,idx);

    % 每次滚动重新定义变量，避免YALMIP变量堆积
    yalmip('clear');

    %% ================== 决策变量 ==================
    P_ab = sdpvar(nl,Np);     % 支路有功
    Q_ab = sdpvar(nl,Np);     % 支路无功
    V_n  = sdpvar(nb,Np);     % 节点电压

    P_n = sdpvar(nb,Np);      % 节点注入
    Q_n = sdpvar(nb,Np);

    P_wt = sdpvar(nb,Np);     % 风电实际出力
    P_pv = sdpvar(nb,Np);     % 光伏实际出力

    P_dg = sdpvar(nb,Np);     % 柴发
    Q_dg = sdpvar(nb,Np);

    P_ch = sdpvar(nb,Np);     % 电储充电
    P_dis = sdpvar(nb,Np);    % 电储放电
    E_bess = sdpvar(nb,Np+1);
    u_ch = binvar(nb,Np);
    u_dis = binvar(nb,Np);

    Pel = sdpvar(nb,Np);      % 电解槽耗电
    Pfc = sdpvar(nb,Np);      % 燃料电池发电
    H = sdpvar(nb,Np+1);
    u_el = binvar(nb,Np);
    u_fc = binvar(nb,Np);

    P_EB = sdpvar(nb,Np);     % 电锅炉
    Tin = sdpvar(1,Np+1);     % 室内温度

    bess_drop = sdpvar(length(BESS_nodes),Np);
    h2_drop = sdpvar(length(H_nodes),Np);

    bess_final_short = sdpvar(length(BESS_nodes),1);
    h2_final_short = sdpvar(length(H_nodes),1);

    %% ================== 约束条件 ==================
    Cons = [];

    %% ---------- 线性电压降约束 ----------
    for ell = 1:nl
        a = line(ell,1);
        b = line(ell,2);

        Cons = [Cons, ...
            V_n(a,:) - V_n(b,:) == ...
            (r_ab(ell) * P_ab(ell,:) + x_ab(ell) * Q_ab(ell,:)) / V0];
    end

    %% ---------- 支路传输功率约束 ----------
    Cons = [Cons, -P_ab_max_win(:) <= P_ab(:) <= P_ab_max_win(:)];
    Cons = [Cons, -Q_ab_max_win(:) <= Q_ab(:) <= Q_ab_max_win(:)];

    %% ---------- 电压上下限约束 ----------
    Cons = [Cons, Vmin <= V_n(:) <= Vmax];
    Cons = [Cons, V_n(root,:) == V0];

    %% ---------- 风光约束 ----------
    Cons = [Cons, P_wt(non_WT_nodes,:) == 0];
    Cons = [Cons, P_pv(non_PV_nodes,:) == 0];

    P_wt_WT = P_wt(WT_nodes,:);
    P_pv_PV = P_pv(PV_nodes,:);

    Cons = [Cons, 0 <= P_wt_WT(:) <= WT_pre_win(:)];
    Cons = [Cons, 0 <= P_pv_PV(:) <= PV_pre_win(:)];

    %% ---------- 柴发约束 ----------
    Cons = [Cons, P_dg(non_DG_nodes,:) == 0];
    Cons = [Cons, Q_dg(non_DG_nodes,:) == 0];

    P_dg_DG = P_dg(DG_nodes,:);
    Q_dg_DG = Q_dg(DG_nodes,:);

    Cons = [Cons, DG_Pmin_kW <= P_dg_DG(:) <= DG_Pmax_kW];
    Cons = [Cons, -300 <= Q_dg_DG(:) <= 300];

    %% ---------- 电储约束 ----------
    Cons = [Cons, P_ch(non_BESS_nodes,:) == 0];
    Cons = [Cons, P_dis(non_BESS_nodes,:) == 0];
    Cons = [Cons, E_bess(non_BESS_nodes,:) == 0];
    Cons = [Cons, u_ch(non_BESS_nodes,:) == 0];
    Cons = [Cons, u_dis(non_BESS_nodes,:) == 0];

    P_ch_BESS = P_ch(BESS_nodes,:);
    P_dis_BESS = P_dis(BESS_nodes,:);
    E_bess_BESS = E_bess(BESS_nodes,:);
    u_ch_BESS = u_ch(BESS_nodes,:);
    u_dis_BESS = u_dis(BESS_nodes,:);

    Cons = [Cons, 0 <= P_ch_BESS(:) <= BESS_Pch_max_kW * u_ch_BESS(:)];
    Cons = [Cons, 0 <= P_dis_BESS(:) <= BESS_Pdis_max_kW * u_dis_BESS(:)];
    Cons = [Cons, u_ch_BESS(:) + u_dis_BESS(:) <= 1];

    Cons = [Cons, BESS_Emin_kWh <= E_bess_BESS(:) <= BESS_Emax_kWh];
    Cons = [Cons, E_bess(BESS_nodes,1) == E_bess_now(BESS_nodes)];

    for t = 1:Np
        Cons = [Cons, ...
            E_bess(BESS_nodes,t+1) == E_bess(BESS_nodes,t) ...
            + eta_ch * P_ch(BESS_nodes,t) * dt_h ...
            - (1/eta_dis) * P_dis(BESS_nodes,t) * dt_h];
    end

    %% ---------- 氢储约束 ----------
    Cons = [Cons, Pel(non_H_nodes,:) == 0];
    Cons = [Cons, Pfc(non_H_nodes,:) == 0];
    Cons = [Cons, H(non_H_nodes,:) == 0];
    Cons = [Cons, u_el(non_H_nodes,:) == 0];
    Cons = [Cons, u_fc(non_H_nodes,:) == 0];

    Pel_H = Pel(H_nodes,:);
    Pfc_H = Pfc(H_nodes,:);
    H_H = H(H_nodes,:);
    u_el_H = u_el(H_nodes,:);
    u_fc_H = u_fc(H_nodes,:);

    Cons = [Cons, 0 <= Pel_H(:) <= Pel_max_kW * u_el_H(:)];
    Cons = [Cons, 0 <= Pfc_H(:) <= Pfc_max_kW * u_fc_H(:)];
    Cons = [Cons, u_el_H(:) + u_fc_H(:) <= 1];

    Cons = [Cons, Hmin_kWh <= H_H(:) <= Hmax_kWh];
    Cons = [Cons, H(H_nodes,1) == H_now(H_nodes)];

    for t = 1:Np
        Cons = [Cons, ...
            H(H_nodes,t+1) == H(H_nodes,t) ...
            + eta_el * Pel(H_nodes,t) * dt_h ...
            - (1/eta_fc) * Pfc(H_nodes,t) * dt_h];
    end

    %% ---------- 电储能、氢储能下降软约束 ----------
    Cons = [Cons, bess_drop(:) >= 0];
    Cons = [Cons, h2_drop(:) >= 0];

    for t = 1:Np
        Cons = [Cons, ...
            bess_drop(:,t) >= E_bess(BESS_nodes,t) - E_bess(BESS_nodes,t+1)];

        Cons = [Cons, ...
            h2_drop(:,t) >= H(H_nodes,t) - H(H_nodes,t+1)];
    end

    %% ---------- 预测窗口末端容量目标软约束 ----------
    Cons = [Cons, bess_final_short(:) >= 0];
    Cons = [Cons, h2_final_short(:) >= 0];

    Cons = [Cons, bess_final_short >= E_target_final - E_bess(BESS_nodes,Np+1)];
    Cons = [Cons, h2_final_short >= H_target_final - H(H_nodes,Np+1)];

    %% ---------- 电锅炉约束 ----------
    Cons = [Cons, P_EB(non_EB_nodes,:) == 0];

    P_EB_EB = P_EB(EB_nodes,:);
    Cons = [Cons, 0 <= P_EB_EB(:) <= EB_Pmax_kW];

    %% ---------- 室内温度约束 ----------
    Q_heat = eta_EB * P_EB(EB_nodes,:) + eta_DG * sum(P_dg(DG_nodes,:),1);

    Cons = [Cons, Tin(1) == Tin_now];

    for t = 1:Np
        Cons = [Cons, ...
            Tin(t+1) == a_T * Tin(t) ...
            + (1-a_T) * Tout_win(t) ...
            + b_T * Q_heat(t)];

        Cons = [Cons, Tin(t) >= Tmin_C];
        Cons = [Cons, Tin(t) <= Tmax_C];
    end

    Cons = [Cons, Tin(Np+1) >= Tmin_C];
    Cons = [Cons, Tin(Np+1) <= Tmax_C];

    %% ---------- 线路潮流约束 ----------
    Cons = [Cons, P_n == -upstream * P_ab + dnstream * P_ab];
    Cons = [Cons, Q_n == -upstream * Q_ab + dnstream * Q_ab];

    %% ---------- 系统功率平衡 ----------
    Cons = [Cons, ...
        P_n + Pd_win + P_EB ...
        - P_dg ...
        - P_pv ...
        - P_wt ...
        - P_dis ...
        + P_ch ...
        - Pfc ...
        + Pel == 0];

    Cons = [Cons, ...
        Q_n + 0.484 * Pd_win - Q_dg == 0];

    %% ================== 目标函数 ==================
    Obj_dg = 50 * sum(P_dg(:));

    Obj_bess = 1.2 * sum(P_dis(:)) + 1.0 * sum(P_ch(:));

    Obj_h2 = 1.8 * sum(Pfc(:)) + 1.5 * sum(Pel(:));

    Obj_dump = 3 * sum(WT_pre_win(1,:) - P_wt(WT_nodes(1),:) ...
                     + WT_pre_win(2,:) - P_wt(WT_nodes(2),:));

    Obj_dump = Obj_dump + 3 * sum(PV_pre_win(1,:) - P_pv(PV_nodes(1),:) ...
                                + PV_pre_win(2,:) - P_pv(PV_nodes(2),:));

    Obj_bess_drop = penalty_bess_drop * sum(bess_drop(:));
    Obj_h2_drop = penalty_h2_drop * sum(h2_drop(:));

    Obj_bess_final = penalty_bess_final * sum(bess_final_short(:));
    Obj_h2_final = penalty_h2_final * sum(h2_final_short(:));

    Obj_EB = 45 * sum(P_EB(:));

    Objective = Obj_dg ...
              + Obj_bess ...
              + Obj_h2 ...
              + Obj_dump ...
              + Obj_EB ...
              + Obj_bess_drop ...
              + Obj_h2_drop ...
              + Obj_bess_final ...
              + Obj_h2_final;

    %% ================== 求解 ==================
    sol = optimize(Cons, Objective, opt);

    if sol.problem ~= 0
        fprintf('第 %d 个时段MPC求解失败！\n', k);
        disp(sol.info);
        solve_flag(k) = sol.problem;
        break;
    else
        solve_flag(k) = 0;
    end

    %% ================== 只执行第一个15min结果 ==================
    P_ab_act(:,k) = double(P_ab(:,1));
    Q_ab_act(:,k) = double(Q_ab(:,1));
    V_n_act(:,k)  = double(V_n(:,1));

    P_n_act(:,k) = double(P_n(:,1));
    Q_n_act(:,k) = double(Q_n(:,1));

    P_wt_act(:,k) = double(P_wt(:,1));
    P_pv_act(:,k) = double(P_pv(:,1));

    P_dg_act(:,k) = double(P_dg(:,1));
    Q_dg_act(:,k) = double(Q_dg(:,1));

    P_ch_act(:,k) = double(P_ch(:,1));
    P_dis_act(:,k) = double(P_dis(:,1));

    Pel_act(:,k) = double(Pel(:,1));
    Pfc_act(:,k) = double(Pfc(:,1));

    P_EB_act(:,k) = double(P_EB(:,1));

    bess_drop_act(:,k) = double(bess_drop(:,1));
    h2_drop_act(:,k) = double(h2_drop(:,1));

    % 状态更新：只取第一个15min结束后的状态
    E_bess_now = double(E_bess(:,2));
    H_now = double(H(:,2));
    Tin_now = double(Tin(2));

    E_bess_act(:,k+1) = E_bess_now;
    H_act(:,k+1) = H_now;
    Tin_act(k+1) = Tin_now;

    Obj_act(k) = double(Objective);

end

%% ================== 判断MPC是否完整完成 ==================
fail_idx = find(solve_flag ~= 0, 1);

if isempty(fail_idx)
    disp('MPC滚动优化完成。');
    last_k = T;
else
    fprintf('MPC在第 %d 个时段中断。\n', fail_idx);
    last_k = fail_idx - 1;
end

%% ================== 结果整理 ==================
if last_k >= 1

    time_index = (1:last_k)';

    result_P_dg = P_dg_act(DG_nodes(1),1:last_k) + P_dg_act(DG_nodes(2),1:last_k);

    result_bess = E_bess_act(BESS_nodes(1),2:last_k+1) ...
                + E_bess_act(BESS_nodes(2),2:last_k+1);

    result_hess = H_act(H_nodes(1),2:last_k+1) ...
                + H_act(H_nodes(2),2:last_k+1);

    % 与你原来的result格式接近：总电储、总氢储、柴发总出力
    result = [double(result_bess); ...
              double(result_hess); ...
              double(result_P_dg)]';

    % 分开看两套电储、两套氢储
    result1 = [double(E_bess_act(BESS_nodes(1),2:last_k+1)); ...
               double(E_bess_act(BESS_nodes(2),2:last_k+1)); ...
               double(H_act(H_nodes(1),2:last_k+1)); ...
               double(H_act(H_nodes(2),2:last_k+1))]';

    % 更完整的结果矩阵，方便后面画图或导出Excel
    result_all = [ ...
        time_index, ...
        sum(Pd_kW(:,1:last_k),1)', ...
        result_P_dg', ...
        P_wt_act(WT_nodes(1),1:last_k)' + P_wt_act(WT_nodes(2),1:last_k)', ...
        P_pv_act(PV_nodes(1),1:last_k)' + P_pv_act(PV_nodes(2),1:last_k)', ...
        P_ch_act(BESS_nodes(1),1:last_k)' + P_ch_act(BESS_nodes(2),1:last_k)', ...
        P_dis_act(BESS_nodes(1),1:last_k)' + P_dis_act(BESS_nodes(2),1:last_k)', ...
        Pel_act(H_nodes(1),1:last_k)' + Pel_act(H_nodes(2),1:last_k)', ...
        Pfc_act(H_nodes(1),1:last_k)' + Pfc_act(H_nodes(2),1:last_k)', ...
        P_EB_act(EB_nodes,1:last_k)', ...
        result_bess', ...
        result_hess', ...
        Tin_act(2:last_k+1)' ...
    ];

    disp('result列含义：');
    disp('[总电储容量, 总氢储容量, 柴发总出力]');
    disp(result);

    disp('result1列含义：');
    disp('[电储9, 电储28, 氢储15, 氢储22]');
    disp(result1);

    disp('result_all列含义：');
    disp('[时段, 总负荷, 柴发, 风电, 光伏, 电储充电, 电储放电, 电解槽, 燃料电池, 电锅炉, 总电储容量, 总氢储容量, 室内温度]');

else
    disp('第1个时段即求解失败，没有可整理的调度结果。');
end

%% ================== 保存最后时刻电储和氢储容量 ==================
if last_k >= 1

    final_E_bess_each = E_bess_act(BESS_nodes,last_k+1);
    final_H_each = H_act(H_nodes,last_k+1);

    final_E_bess_total = sum(final_E_bess_each);
    final_H_total = sum(final_H_each);

    final_storage_capacity = struct();
    final_storage_capacity.last_k = last_k;
    final_storage_capacity.BESS_nodes = BESS_nodes;
    final_storage_capacity.H_nodes = H_nodes;
    final_storage_capacity.final_E_bess_each = final_E_bess_each;
    final_storage_capacity.final_H_each = final_H_each;
    final_storage_capacity.final_E_bess_total = final_E_bess_total;
    final_storage_capacity.final_H_total = final_H_total;

    save('final_storage_capacity_network_MPC.mat', ...
        'final_storage_capacity', ...
        'final_E_bess_each', ...
        'final_H_each', ...
        'final_E_bess_total', ...
        'final_H_total', ...
        'last_k');

    fprintf('最后时刻电储容量：节点%d = %.4f kWh，节点%d = %.4f kWh，总计 %.4f kWh\n', ...
        BESS_nodes(1), final_E_bess_each(1), ...
        BESS_nodes(2), final_E_bess_each(2), ...
        final_E_bess_total);

    fprintf('最后时刻氢储容量：节点%d = %.4f kWh，节点%d = %.4f kWh，总计 %.4f kWh\n', ...
        H_nodes(1), final_H_each(1), ...
        H_nodes(2), final_H_each(2), ...
        final_H_total);

    disp('已保存 final_storage_capacity_network_MPC.mat');

end